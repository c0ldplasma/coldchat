import 'dart:io';

import 'package:coldchat/data/notifications_cubit.dart';
import 'package:coldchat/data/repositories/mention_repository.dart';
import 'package:coldchat/irc/message.dart' as irc;
import 'package:coldchat/tmi/channel/channel.dart';
import 'package:coldchat/tmi/channel/messages/channel_message_chat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';

import '../tmi/client/fake_client.dart';

final _now = DateTime(2026, 12, 24, 12);

ChannelMessageChat _message(String id, {Duration age = Duration.zero, String channel = '#a'}) => ChannelMessageChat(
  message: irc.Message.fromEvent(
    '@display-name=Ronni;id=$id;user-id=1337 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG $channel :hi there $id',
  ),
  dateTime: _now.subtract(age),
);

List<String> _ids(Iterable<Mention> mentions) => [for (final mention in mentions) mention.message.id];
List<String> _unread(NotificationsCubit cubit) => _ids(cubit.state.mentions.where((mention) => mention.unread));
List<String> _new(NotificationsCubit cubit) => _ids(cubit.state.mentions.where((mention) => mention.isNew));

void main() {
  group('keptMentions', () {
    Mention mention(int i, {required bool unread}) => Mention(
      _message('$i', age: Duration(minutes: 1000 - i)),
      unread: unread,
    );

    test('drops what is older than 7 days, read or not', () {
      final kept = keptMentions([
        Mention(_message('old-unread', age: const Duration(days: 8)), unread: true),
        Mention(_message('old-read', age: const Duration(days: 7, minutes: 1)), unread: false),
        Mention(_message('kept', age: const Duration(days: 6)), unread: false),
      ], now: _now);
      expect(_ids(kept), ['kept']);
    });

    test('over the limit, the oldest read ones go first', () {
      final kept = keptMentions([
        mention(0, unread: true),
        mention(1, unread: false),
        for (var i = 2; i <= maxMentions; i++) mention(i, unread: i.isEven),
      ], now: _now);
      expect(kept, hasLength(maxMentions));
      expect(_ids(kept).take(2), ['0', '2']);
    });

    test('with only unread ones over the limit, the oldest go', () {
      final kept = keptMentions([
        for (var i = 0; i < maxMentions + 5; i++) mention(i, unread: true),
      ], now: _now);
      expect(kept, hasLength(maxMentions));
      expect(kept.first.message.id, '5');
    });
  });

  test('mentionSections groups what follows each other in the same channel, newest first', () {
    Mention mention(String id, String channel) => Mention(_message(id, channel: channel), unread: false);
    final sections = mentionSections([
      mention('1', '#a'),
      mention('2', '#b'),
      mention('3', '#a'),
      mention('4', '#a'),
    ]);
    expect(sections.map(_ids), [
      ['4', '3'],
      ['2'],
      ['1'],
    ]);
    expect(mentionSections([]), isEmpty);
  });

  group('NotificationsCubit', () {
    late NotificationsCubit cubit;
    setUp(() => cubit = NotificationsCubit(now: () => _now));
    tearDown(() => cubit.close());

    test('counts a new mention once', () {
      cubit
        ..add(_message('1'))
        ..add(_message('1'));
      expect(cubit.state.unread, 1);
    });

    test('puts an older one from the chat history in its place', () {
      cubit
        ..add(_message('new'))
        ..add(_message('old', age: const Duration(hours: 1)));
      expect(_ids(cubit.state.mentions), ['old', 'new']);
    });

    test('one seen in its chat is read but stays in the list', () {
      cubit
        ..add(_message('1'))
        ..add(_message('2'))
        ..markRead({'1'});
      expect(_unread(cubit), ['2']);
      expect(cubit.state.mentions, hasLength(2));
    });

    test('opening the list reads everything and marks what was new until it is closed', () {
      cubit
        ..add(_message('1'))
        ..add(_message('2'))
        ..markRead({'1'})
        ..listOpened();
      expect(cubit.state.unread, 0);
      expect(_new(cubit), ['2']);

      cubit.add(_message('3'));
      expect(cubit.state.unread, 0);
      expect(_new(cubit), ['2', '3']);

      cubit.listClosed();
      expect(_new(cubit), isEmpty);
      cubit.add(_message('4'));
      expect(_unread(cubit), ['4']);
    });
  });

  group('across launches', () {
    late Directory tempDir;
    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('coldchat_notifications_test');
      Hive.init(tempDir.path);
    });
    tearDown(() async {
      await Hive.close();
      tempDir.deleteSync(recursive: true);
    });

    /// Ends the app with [cubit] and starts it again at [now].
    Future<NotificationsCubit> restart(
      NotificationsCubit? cubit, {
      DateTime? now,
      Channel? Function(String)? channelNamed,
    }) async {
      await pumpEventQueue();
      await cubit?.close();
      await Hive.close();
      Hive.init(tempDir.path);
      final next = NotificationsCubit(
        repository: await MentionRepository.open(),
        now: () => now ?? _now,
        channelNamed: channelNamed,
      );
      addTearDown(next.close);
      return next;
    }

    test('the mentions and which are unread are kept, with their channel', () async {
      final client = FakeClient();
      addTearDown(client.whispers.close);
      final channel = Channel(client: client, name: '#a');
      addTearDown(channel.close);
      var cubit = await restart(null);
      cubit
        ..add(_message('1', age: const Duration(minutes: 2)))
        ..add(_message('2', age: const Duration(minutes: 1)))
        ..markRead({'1'});

      cubit = await restart(cubit, channelNamed: (name) => name == '#a' ? channel : null);

      expect(_ids(cubit.state.mentions), ['1', '2']);
      expect(_unread(cubit), ['2']);
      final message = cubit.state.mentions.last.message;
      expect(message.body, 'hi there 2');
      expect(message.dateTime, _now.subtract(const Duration(minutes: 1)));
      expect(message.channel, channel);
    });

    test('of a channel left since, the name is still known', () async {
      var cubit = await restart(null);
      cubit.add(_message('1'));
      cubit = await restart(cubit);
      expect(cubit.state.mentions.single.message.channel, isNull);
      expect(cubit.state.mentions.single.message.channelName, '#a');
    });

    test('cleared and expired ones are gone from storage too', () async {
      var cubit = await restart(null);
      cubit
        ..add(_message('1'))
        ..clear();
      cubit = await restart(cubit);
      expect(cubit.state.mentions, isEmpty);

      cubit.add(_message('2'));
      cubit = await restart(cubit, now: _now.add(const Duration(days: 8)));
      expect(cubit.state.mentions, isEmpty);
      await pumpEventQueue();
      expect(Hive.box<dynamic>(MentionRepository.boxName).isEmpty, isTrue);
    });

    test('an unreadable entry is dropped', () async {
      final box = await Hive.openBox<dynamic>(MentionRepository.boxName);
      await box.putAll({
        'a': 'not a map',
        'b': {'raw': '', 'sentAt': _now.millisecondsSinceEpoch, 'unread': true},
      });
      expect((await restart(null)).state.mentions, isEmpty);
    });
  });
}
