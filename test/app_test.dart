import 'dart:io';

import 'package:coldchat/app.dart';
import 'package:coldchat/data/emote_button_icon.dart';
import 'package:coldchat/data/filesharing/upload_queue_cubit.dart';
import 'package:coldchat/data/live/live_channels_cubit.dart';
import 'package:coldchat/data/notifications_cubit.dart';
import 'package:coldchat/data/repositories/account_repository.dart';
import 'package:coldchat/data/repositories/channel_repository.dart';
import 'package:coldchat/data/repositories/custom_command_repository.dart';
import 'package:coldchat/data/repositories/nickname_repository.dart';
import 'package:coldchat/data/repositories/seen_mentions_repository.dart';
import 'package:coldchat/data/repositories/settings_repository.dart';
import 'package:coldchat/data/settings/application_appearance.dart';
import 'package:coldchat/data/settings/chat_settings.dart';
import 'package:coldchat/data/settings/message_appearance.dart';
import 'package:coldchat/hive_registrar.g.dart';
import 'package:coldchat/irc/message.dart' as irc;
import 'package:coldchat/tmi/channel/channel.dart';
import 'package:coldchat/tmi/channel/messages/channel_message_chat.dart';
import 'package:coldchat/tmi/client/client.dart';
import 'package:coldchat/tmi/connection/connection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:provider/provider.dart';

import 'api/fake_api.dart';
import 'tmi/client/fake_client.dart';

/// No last shown channel.
class _FakeChannelRepository implements ChannelRepository {
  @override
  String? lastChannel;

  @override
  Future<void> setLastChannel(String name) async => lastChannel = name;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Kept in memory: a Hive write in a test's fake time never finishes.
class _FakeSeenMentions implements SeenMentionsRepository {
  final Set<String> _ids = {};

  @override
  bool contains(String messageId) => _ids.contains(messageId);

  @override
  void markSeen(String messageId, {DateTime? now}) => _ids.add(messageId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempDir;
  // Made outside the tests' fake time: a connection starts a periodic watchdog the tests would report as pending.
  late Connection transmitter;

  setUpAll(() async {
    transmitter = Connection(name: 'transmitter');
    Hive.registerAdapters();
    tempDir = Directory.systemTemp.createTempSync('coldchat_app_test');
    Hive.init(tempDir.path);
    final settings = await Hive.openBox<dynamic>('Settings');
    // Stored up front: a setting read for the first time is written to the box, and a write started in a test's fake
    // time never finishes, which would keep Hive from closing.
    await settings.put(SettingsRepository.messageAppearanceKey, MessageAppearance());
    // Past the start screen of a fresh install, so the home page shows its tabs.
    await settings.put(SettingsRepository.startScreenDoneKey, true);
    await settings.put(SettingsRepository.chatSettingsKey, ChatSettings());
    await settings.put(SettingsRepository.applicationAppearanceKey, ApplicationAppearance());
    await Hive.openBox<dynamic>('AccountSettings');
    await Hive.openBox<dynamic>('TwitchAccounts');
    await Hive.openBox<dynamic>(NicknameRepository.boxName);
    await Hive.openBox<dynamic>(CustomCommandRepository.boxName);
  });

  tearDownAll(() async {
    await transmitter.close();
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<void> showApp(
    WidgetTester tester,
    FakeClient client,
    NotificationsCubit notifications, {
    String? lastChannel,
  }) async {
    addTearDown(notifications.close);
    addTearDown(client.closeFocusRequests);
    addTearDown(client.whispers.close);
    addTearDown(client.channels.close);
    final uploads = UploadQueueCubit(api: offlineApi());
    addTearDown(uploads.close);
    final settings = SettingsRepository(Hive.box<dynamic>('Settings'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<Client>.value(value: client),
          Provider<ChannelRepository>.value(value: _FakeChannelRepository()..lastChannel = lastChannel),
          Provider<SettingsRepository>.value(value: settings),
          Provider<NicknameRepository>.value(
            value: NicknameRepository(Hive.box<dynamic>(NicknameRepository.boxName)),
          ),
          Provider<AccountRepository>.value(
            value: AccountRepository(Hive.box<dynamic>('TwitchAccounts'), Hive.box<dynamic>('AccountSettings')),
          ),
          Provider<CustomCommandRepository>.value(
            value: CustomCommandRepository(Hive.box<dynamic>(CustomCommandRepository.boxName)),
          ),
          Provider<EmoteButtonIcon>.value(value: EmoteButtonIcon(settings, api: offlineApi())),
          Provider<SeenMentionsRepository>.value(value: _FakeSeenMentions()),
          BlocProvider<NotificationsCubit>.value(value: notifications),
          BlocProvider<UploadQueueCubit>.value(value: uploads),
          BlocProvider<LiveChannelsCubit>(
            create: (_) => LiveChannelsCubit(
              helix: () => null,
              logins: () => const [],
              channelChanges: const Stream.empty(),
              accountChanges: ChangeNotifier(),
              watchLifecycle: false,
            ),
          ),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the app listens to the client while shown and stops when it is removed', (tester) async {
    final client = FakeClient(transmitter: transmitter);
    await showApp(tester, client, NotificationsCubit());
    expect(client.listeners, hasLength(1));

    // Removing the app disposes it; it must not look up the client through its deactivated context then.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
    expect(client.listeners, isEmpty);
  });

  testWidgets('the bell counts a mention only if it is not in the chat on screen', (tester) async {
    final client = FakeClient(transmitter: transmitter, ownLogin: 'me');
    final shown = Channel(client: client, name: '#shown');
    final other = Channel(client: client, name: '#other');
    addTearDown(shown.close);
    addTearDown(other.close);
    (client.channels as FakeChannels).show([shown, other]);
    final notifications = NotificationsCubit();
    await showApp(tester, client, notifications, lastChannel: '#shown');

    // Like Client does for a PRIVMSG.
    void receive(Channel channel, String id) {
      final message = ChannelMessageChat(
        message: irc.Message.fromEvent(
          '@display-name=Ronni;id=$id;user-id=1337 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG ${channel.name} :hi @me',
        ),
        dateTime: DateTime.now(),
        channel: channel,
      );
      for (final listener in client.listeners) {
        listener.onMessageReceived(message);
      }
      channel.channelMessages.add(message);
    }

    // Read within the frame that shows it, so no frame ever has the badge.
    receive(shown, '1');
    for (var i = 0; i < 5; i++) {
      await tester.pump();
      expect(notifications.state.unread, 0);
      expect(find.text('1'), findsNothing);
    }
    expect(notifications.state.mentions, hasLength(1));

    receive(other, '2');
    await tester.pump();
    await tester.pump();
    expect(notifications.state.unread, 1);
    expect(find.text('1'), findsOneWidget);
    // Lets the timer that hides the chat's controls run out.
    await tester.pump(const Duration(seconds: 10));
  });
}
