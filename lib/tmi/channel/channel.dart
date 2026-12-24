import 'dart:async';
import 'dart:developer';

import 'package:bloc/bloc.dart';

import '../../data/custom_badge.dart';
import '../../data/emote.dart';
import '../../irc/message.dart' as irc;
import '../../sources/badge_source.dart';
import '../../sources/chat_source.dart';
import '../../sources/emoji_source.dart';
import '../../sources/emote_source.dart';
import '../badges.dart';
import '../client/client.dart';
import '../connection/connection_state.dart';
import '../emotes.dart';
import '../moderation.dart';
import '../tmi_exception.dart';
import '../user.dart';
import 'can_send.dart';
import 'channel_event.dart';
import 'channel_info.dart';
import 'channel_message.dart';
import 'channel_messages.dart';
import 'channel_state.dart';
import 'composer_draft.dart';
import 'message_jump.dart';
import 'messages/channel_message_chat.dart';
import 'messages/channel_message_state_change.dart';
import 'transmitter_join.dart';

class Channel extends Bloc<ChannelEvent, ChannelState> {
  Client client;
  String? id;
  String name;
  Timer? suspensionTimer;
  ChannelMessages channelMessages = ChannelMessages();
  List<String> pendingHistoryCached = const [];
  bool recentMessagesFetched = false;
  bool recentMessagesEverFetched = false;
  bool joinPriority = false;
  bool joinBackfillDone = false;
  Emotes channelEmotes = Emotes();
  Badges channelBadges = Badges();
  ChannelInfo channelInfo = ChannelInfo();

  /// Whether the logged-in user is a moderator here, from the `badges` of the last USERSTATE the transmitter got.
  /// Twitch sends one after joining and after each own message; it's reset by [transmitterParted], because the
  /// account may change before the next join.
  bool ownUserIsModerator = false;

  /// Whether the transmitter has joined this channel, see [TransmitterJoin]. [state] is about the receiver.
  final TransmitterJoin transmitterJoin = TransmitterJoin();

  /// The transmitter left the channel (reconnect, account switch, logout): forget what was known about the own user
  /// here until the next JOIN and USERSTATE.
  void transmitterParted() {
    ownUserIsModerator = false;
    transmitterJoin.parted();
  }

  /// Whether the account with [userId] can ban and time out users here: it's the broadcaster or a moderator.
  bool canModerate(String? userId) => userId != null && id != null && (id == userId || ownUserIsModerator);

  /// Takes [ownUserIsModerator] from the `badges` of [userState], a USERSTATE for this channel.
  void applyUserState(irc.Message userState) => ownUserIsModerator = hasModeratorBadge(userState.tags['badges']);

  /// The unsent composer text and reply target, kept here because the channel's view is disposed when its tab is
  /// off screen.
  final ComposerDraft composerDraft = ComposerDraft();

  /// The message the chat view should scroll to, e.g. after a tap on a mention in the bell.
  final MessageJump messageJump = MessageJump();

  CanSend? _canSendCubit;

  /// [canSend] as state, for the composer. Made on first use, so a channel that is never shown doesn't follow the
  /// transmitter.
  CanSend get canSendCubit => _canSendCubit ??= CanSend(transmitter: client.transmitter, join: transmitterJoin);

  // O(1) lookup maps for message building, rebuilt lazily and invalidated when
  // the underlying emote/badge sets change. Avoids concatenating the channel +
  // global lists and linear-scanning them for every word of every message.
  Map<String, Emote>? _emoteLookup;
  Map<String, CustomBadge>? _badgeLookup;
  final List<StreamSubscription<dynamic>> _lookupSubs = [];

  // Global emotes/badges take lower precedence than channel ones (a channel
  // emote with the same code wins), matching the previous channel-first
  // concatenation + firstWhere behavior.
  Map<String, Emote> get emoteLookup {
    final cached = _emoteLookup;
    if (cached != null) return cached;
    final map = <String, Emote>{};
    for (final e in client.globals.emotes.state) {
      // Emojis stay plain text so they render in the platform's emoji font,
      // the same as emojis attached to other text already do.
      if (e.source is EmojiSource) continue;
      map[e.code ?? e.name] = e;
    }
    for (final e in channelEmotes.state) {
      map[e.code ?? e.name] = e;
    }
    return _emoteLookup = map;
  }

  Map<String, CustomBadge> get badgeLookup {
    final cached = _badgeLookup;
    if (cached != null) return cached;
    final map = <String, CustomBadge>{};
    for (final b in client.globals.badges.state) {
      map[b.id] = b;
    }
    for (final b in channelBadges.state) {
      map[b.id] = b;
    }
    return _badgeLookup = map;
  }

  Channel({
    required this.client,
    required this.name,
  }) : super(ChannelDisconnected()) {
    _lookupSubs.addAll([
      channelEmotes.stream.listen((_) => _emoteLookup = null),
      client.globals.emotes.stream.listen((_) => _emoteLookup = null),
      channelBadges.stream.listen((_) => _badgeLookup = null),
      client.globals.badges.stream.listen((_) => _badgeLookup = null),
    ]);
    // Hydrate channel emotes/badges from disk immediately on construction —
    // keyed by channel login, which (unlike the room id) is known before
    // ROOMSTATE arrives. This ensures history messages built early (e.g. via
    // the chat view's eager recent-messages fetch) already resolve third
    // party emotes instead of rendering them as plain text until the network
    // refresh lands.
    _hydrateFromCache();

    on<ChannelJoin>((event, emit) async {
      emit(ChannelConnecting(receiver: event.receiver, transmitter: event.transmitter));
    });

    on<ChannelPart>((event, emit) async {
      // Reset the lazy-fetch + post-join-backfill latches so the next JOIN
      // pulls fresh recent-messages instead of trusting the snapshot we
      // already drained before the disconnect.
      recentMessagesFetched = false;
      joinBackfillDone = false;
      emit(ChannelDisconnected());
    });

    on<ChannelConnect>((event, emit) async {
      if (state is! ChannelStateWithConnection) {
        return;
      }

      final realState = state as ChannelStateWithConnection;
      emit(ChannelConnected(receiver: realState.receiver, transmitter: realState.transmitter));
    });

    on<ChannelBan>((event, emit) async {
      if (state is! ChannelStateWithConnection) {
        return;
      }

      final realState = state as ChannelStateWithConnection;
      emit(ChannelBanned(receiver: realState.receiver, transmitter: realState.transmitter));
    });

    on<ChannelTimeout>((event, emit) async {
      if (state is! ChannelStateWithConnection) {
        return;
      }

      final realState = state as ChannelStateWithConnection;
      emit(ChannelBanned(receiver: realState.receiver, transmitter: realState.transmitter));
      suspensionTimer = Timer(event.duration, () {
        emit(realState);
      });
      // emit(ChannelConnected(receiver: realState.receiver, transmitter: realState.transmitter));
    });

    on<ChannelSuspend>((event, emit) async {
      if (state is! ChannelStateWithConnection) {
        return;
      }

      final realState = state as ChannelStateWithConnection;
      emit(ChannelSuspended(receiver: realState.receiver, transmitter: realState.transmitter));
    });
  }

  @override
  Future<void> close() {
    suspensionTimer?.cancel();
    for (final sub in _lookupSubs) {
      unawaited(sub.cancel());
    }
    unawaited(_canSendCubit?.close());
    unawaited(composerDraft.close());
    unawaited(messageJump.close());
    unawaited(transmitterJoin.close());
    return super.close();
  }

  ChannelMessage? _currentStatusMessage;

  void _replaceStatusMessage(ChannelMessage message) {
    final previous = _currentStatusMessage;
    _currentStatusMessage = message;
    channelMessages.replace(previous, message);
  }

  // Note: channel events (join/part/etc.) are intentionally not surfaced as
  // chat messages — only the resulting state change is shown (see onChange).

  @override
  void onChange(Change<ChannelState> change) {
    suspensionTimer?.cancel();
    suspensionTimer = null;

    _replaceStatusMessage(ChannelMessageStateChange(channel: this, change: change, dateTime: DateTime.now()));
    super.onChange(change);
  }

  /// Whether a message sent now would reach the channel. Before the transmitter's JOIN is answered (e.g. while it
  /// waits for the JOIN rate limit after an account switch) or while the transmitter is down, Twitch would drop it.
  /// Reading the chat doesn't matter here: that's the receiver's job.
  bool get canSend =>
      canSendWith(transmitterConnected: client.transmitter.isConnected, transmitterJoined: transmitterJoin.state);

  /// [canSend]: the transmitter is connected and Twitch acknowledged its JOIN of the channel.
  static bool canSendWith({required bool transmitterConnected, required bool transmitterJoined}) =>
      transmitterConnected && transmitterJoined;

  /// What the composer offers right now, see [SendAvailability].
  SendAvailability get sendAvailability =>
      sendAvailabilityWith(transmitter: client.transmitter.state, transmitterJoined: transmitterJoin.state);

  /// [sendAvailability]: the transmitter is only disconnected while logged out (logging out closes it, and a dropped
  /// connection reconnects), and locked in [ConnectionInvalidCredentials] when Twitch refused the login. Both need a
  /// login before anything can be sent.
  static SendAvailability sendAvailabilityWith({
    required ConnectionState transmitter,
    required bool transmitterJoined,
  }) {
    if (transmitter is ConnectionDisconnected || transmitter is ConnectionInvalidCredentials) {
      return SendAvailability.needsLogin;
    }
    return canSendWith(transmitterConnected: transmitter is ConnectionConnected, transmitterJoined: transmitterJoined)
        ? SendAvailability.ready
        : SendAvailability.connecting;
  }

  /// Sends [message] to the channel. Does nothing unless [canSend]; callers check it first so typed text isn't lost.
  Future<void> send(
    String message, {
    Map<String, String>? tags,
  }) async {
    if (!canSend) return;

    if (tags?.isEmpty == true) tags = null;

    var ircMessageToSend = 'PRIVMSG $name :$message';
    if (tags != null) {
      ircMessageToSend = '@${tags.entries.map((entry) => '${entry.key}=${entry.value}').join(';')} $ircMessageToSend';
    }

    unawaited(client.transmitter.send(ircMessageToSend));
  }

  Future<void> refresh() async {
    // Capture the signature BEFORE hydrating: messages may have already been
    // built against an empty emote set (e.g. the chat view eagerly inserts
    // history before ROOMSTATE). If we sampled after hydrate, an empty->cache
    // jump would be invisible and — when the network returns the same set as
    // the cache — the rebuild would be skipped, leaving those early messages
    // showing emote codes as plain text.
    final before = _emoteBadgeSignature();

    _hydrateFromCache();

    final emotesFuture = refreshEmotes();
    final badgesFuture = refreshBadges();
    final refreshChannelFuture = refreshChannelUser();

    await Future.wait([emotesFuture, badgesFuture]);

    if (_emoteBadgeSignature() != before) {
      await rebuildMessages();
    }

    await refreshChannelFuture;
  }

  String _emoteBadgeSignature() {
    final emotes = channelEmotes.state.map((e) => e.id).join(',');
    final badges = channelBadges.state.map((b) => b.id).join(',');
    return '${channelEmotes.state.length}:$emotes|${channelBadges.state.length}:$badges';
  }

  // Rebuild already-rendered chat messages in small batches, yielding to the
  // event loop between them so a large backlog doesn't block scrolling for a
  // second or two while emote/badge data is reapplied.
  Future<void> rebuildMessages() async {
    final messages = channelMessages.state.whereType<ChannelMessageChat>().toList();
    var processed = 0;
    for (final message in messages) {
      message.build();
      if (++processed % 20 == 0) await Future<void>.delayed(Duration.zero);
    }
    channelMessages.refresh();
  }

  /// Rebuild the messages of one user, e.g. when their BetterTTV Pro badge
  /// becomes known.
  void rebuildMessagesFrom(String userId) {
    var changed = false;
    for (final message in channelMessages.state.whereType<ChannelMessageChat>()) {
      if (message.user.id != userId) continue;
      message.build();
      changed = true;
    }
    if (changed) channelMessages.refresh();
  }

  Future<void> refreshEmotes() async {
    if (id == null) throw const TmiException('invalid channel id');

    final emoteSources = client.sources.whereType<EmoteSource>();
    final results = await Future.wait(
      emoteSources.map((emoteSource) async {
        try {
          return await emoteSource.channelEmotes(id!).timeout(ChatSource.timeout);
        } catch (e) {
          log('Couldn\'t get ${emoteSource.name} channel emotes for $name ($id): $e');
          // A source that's down keeps what it gave last time, instead of its emotes disappearing until it's back.
          return [...channelEmotes.state.where((emote) => emote.source.name == emoteSource.name)];
        }
      }),
    );

    final merged = [for (final list in results) ...list];
    channelEmotes.emit(merged);
    unawaited(client.cache?.saveChannelEmotes(_cacheKey, merged));
  }

  Future<void> refreshBadges() async {
    if (id == null) throw const TmiException('invalid channel id');

    final badgeSources = client.sources.whereType<BadgeSource>();
    final results = await Future.wait(
      badgeSources.map((badgeSource) async {
        try {
          return await badgeSource.channelBadges(id!).timeout(ChatSource.timeout);
        } catch (e) {
          log('Couldn\'t get ${badgeSource.name} channel badges for $name ($id): $e');
          return [...channelBadges.state.where((badge) => badge.source.name == badgeSource.name)];
        }
      }),
    );

    final merged = [for (final list in results) ...list];
    channelBadges.emit(merged);
    unawaited(client.cache?.saveChannelBadges(_cacheKey, merged));
  }

  String get _cacheKey => name.replaceFirst('#', '').toLowerCase();

  void _hydrateFromCache() {
    final cache = client.cache;
    if (cache == null) return;
    if (channelEmotes.state.isEmpty) {
      final cached = cache.loadChannelEmotes(_cacheKey);
      if (cached.isNotEmpty) channelEmotes.emit(cached);
    }
    if (channelBadges.state.isEmpty) {
      final cached = cache.loadChannelBadges(_cacheKey);
      if (cached.isNotEmpty) channelBadges.emit(cached);
    }
  }

  Future<void> refreshChannelUser() async {
    final tokenData = client.session.apiTokenData;
    if (tokenData == null) return;
    try {
      channelInfo.emit(await client.helix.forToken(tokenData).profile(name.replaceFirst('#', '')));
    } catch (e) {
      log('Couldn\'t get channel info for $name: $e');
    }
  }

  /// Everyone who wrote in the loaded chat, most recent first. Twitch only
  /// gives the full viewer list to the channel's moderators, so the chatter
  /// list and @-autocomplete use the people actually talking.
  List<User> get recentChatters => chattersIn(channelMessages.state);

  /// The users who wrote a chat message in [messages] (oldest first), most recent first and each once.
  static List<User> chattersIn(List<ChannelMessage> messages) {
    final seen = <String>{};
    final chatters = <User>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message is! ChannelMessageChat) continue;
      final login = message.user.login;
      if (login == null || !seen.add(login)) continue;
      chatters.add(message.user);
    }
    return chatters;
  }
}
