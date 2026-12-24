import 'dart:async';
import 'dart:developer';

import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../irc/message.dart' as irc;
import '../tmi/channel/channel.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import 'repositories/mention_repository.dart';

/// A message that mentions the user, in the bell's list.
class Mention {
  final ChannelMessageChat message;

  /// Not seen yet, neither in its chat nor in the list. The badge on the bell counts these.
  final bool unread;

  /// Was unread when the list was opened, or came in while it's open: marked there, although it's read now.
  final bool isNew;

  const Mention(this.message, {required this.unread, this.isNew = false});
}

class NotificationsCubitState {
  /// Oldest first.
  final List<Mention> mentions;

  /// How many of [mentions] are unread.
  final int unread;

  NotificationsCubitState(this.mentions) : unread = mentions.where((mention) => mention.unread).length;
}

/// The mentions in the bell's list and which of them are unread, kept between launches.
///
/// A mention is read once it was seen: on screen in its chat ([markRead], from `MentionsSeenTracker`), or in the list
/// ([listOpened]). Reading it doesn't remove it; [clear] and [keptMentions] do.
class NotificationsCubit extends Cubit<NotificationsCubitState> {
  final MentionRepository? _repository;
  final DateTime Function() _now;

  /// Built from the stored lines at startup, before all emotes and badges were known.
  final List<ChannelMessageChat> _restored = [];
  bool _listOpen = false;

  /// Without a [repository] nothing is kept. [channelNamed] finds the joined channel of a stored mention, for its
  /// emotes and badges.
  NotificationsCubit({
    MentionRepository? repository,
    Channel? Function(String name)? channelNamed,
    this._now = DateTime.now,
  }) : _repository = repository,
       super(NotificationsCubitState(const [])) {
    if (repository == null) return;
    final mentions = <Mention>[];
    for (final stored in repository.load()) {
      try {
        final line = irc.Message.fromEvent(stored.raw);
        final message = ChannelMessageChat(
          message: line,
          dateTime: stored.sentAt,
          channel: channelNamed?.call(line.parameters.first),
        );
        _restored.add(message);
        mentions.add(Mention(message, unread: stored.unread));
      } catch (e) {
        log('Dropping a stored mention that can\'t be read: $e');
      }
    }
    _update(mentions);
  }

  void add(ChannelMessageChat message) {
    if (isClosed || state.mentions.any((mention) => mention.message.id == message.id)) return;
    final mentions = [...state.mentions];
    // Chat history brings in older ones after newer ones.
    final newer = mentions.indexWhere((mention) => mention.message.dateTime.isAfter(message.dateTime));
    mentions.insert(
      newer < 0 ? mentions.length : newer,
      Mention(message, unread: !_listOpen, isNew: _listOpen),
    );
    _update(mentions);
  }

  /// The mentions with these message ids were seen in their chat.
  void markRead(Set<String> ids) {
    if (isClosed || !state.mentions.any((mention) => mention.unread && ids.contains(mention.message.id))) return;
    _update([
      for (final mention in state.mentions)
        ids.contains(mention.message.id) ? Mention(mention.message, unread: false, isNew: mention.isNew) : mention,
    ]);
  }

  /// The bell's list is shown: everything in it is read, now and while it stays open.
  void listOpened() {
    if (isClosed) return;
    _listOpen = true;
    for (final message in _restored) {
      message.build();
    }
    _restored.clear();
    _update([for (final mention in state.mentions) Mention(mention.message, unread: false, isNew: mention.unread)]);
  }

  void listClosed() {
    _listOpen = false;
    if (isClosed || !state.mentions.any((mention) => mention.isNew)) return;
    _update([for (final mention in state.mentions) Mention(mention.message, unread: mention.unread)]);
  }

  void clear() => _update(const []);

  void _update(List<Mention> mentions) {
    final kept = keptMentions(mentions, now: _now());
    emit(NotificationsCubitState(kept));
    unawaited(
      _repository?.save([
        for (final Mention(:message, :unread) in kept)
          StoredMention(id: message.id, raw: message.message.raw, sentAt: message.dateTime, unread: unread),
      ]),
    );
  }
}

/// [mentions] (oldest first) as the bell's list shows them: newest first, in sections of mentions that follow each other
/// in the same channel. A channel gets another section when mentions of others are in between.
List<List<Mention>> mentionSections(List<Mention> mentions) => [
  ...mentions.reversed.splitBetween((a, b) => a.message.channelName != b.message.channelName),
];

/// How long a mention stays in the bell's list, read or not.
const Duration mentionLifetime = Duration(days: 7);

/// How many mentions the bell's list holds at most.
const int maxMentions = 200;

/// The ones of [mentions] (oldest first) that stay in the bell's list: none older than [mentionLifetime], and at most
/// [maxMentions]. Over that, the oldest read ones go first, and unread ones only when no read ones are left.
List<Mention> keptMentions(List<Mention> mentions, {required DateTime now}) {
  final oldest = now.subtract(mentionLifetime);
  final recent = [...mentions.where((mention) => !mention.message.dateTime.isBefore(oldest))];
  var excess = recent.length - maxMentions;
  if (excess <= 0) return recent;
  recent.removeWhere((mention) => !mention.unread && excess-- > 0);
  return recent.length > maxMentions ? recent.sublist(recent.length - maxMentions) : recent;
}
