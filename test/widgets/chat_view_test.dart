import 'dart:async';
import 'dart:io';

import 'package:coldchat/data/notifications_cubit.dart';
import 'package:coldchat/data/repositories/account_repository.dart';
import 'package:coldchat/data/repositories/nickname_repository.dart';
import 'package:coldchat/data/repositories/settings_repository.dart';
import 'package:coldchat/data/settings/message_appearance.dart';
import 'package:coldchat/hive_registrar.g.dart';
import 'package:coldchat/irc/message.dart' as irc;
import 'package:coldchat/l10n/app_localizations.dart';
import 'package:coldchat/sheets/user.dart';
import 'package:coldchat/theme/coldchat_theme.dart';
import 'package:coldchat/tmi/channel/channel.dart';
import 'package:coldchat/tmi/channel/messages/channel_message_chat.dart';
import 'package:coldchat/tmi/client/client.dart';
import 'package:coldchat/widgets/avatar_button.dart';
import 'package:coldchat/widgets/chat_message.dart';
import 'package:coldchat/widgets/chat_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:provider/provider.dart';

import '../tmi/client/fake_client.dart';

/// Message number [i] in `#ronni`, sent [i] minutes after the first.
ChannelMessageChat _message(int i) => ChannelMessageChat(
  message: irc.Message.fromEvent(
    '@display-name=Ronni;id=message-$i;user-id=1337 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG #ronni :message $i',
  ),
  dateTime: DateTime(2026, 11, 20).add(Duration(minutes: i)),
);

void main() {
  group('chatListTopPadding', () {
    test('keeps 8 px below the given inset until the overlay is measured', () {
      expect(chatListTopPadding(insetTop: 47.0, overlayHeight: 0.0), 55.0);
      expect(chatListTopPadding(insetTop: 0.0, overlayHeight: 0.0), 8.0);
    });

    test('reaches below the floating search bar and avatar once they are measured', () {
      expect(chatListTopPadding(insetTop: 47.0, overlayHeight: 47.0 + 64.0), 111.0);
      expect(chatListTopPadding(insetTop: 0.0, overlayHeight: 56.0), 56.0);
    });
  });

  group('ChatView', () {
    late Directory tempDir;
    late SettingsRepository settings;
    late NotificationsCubit notifications;

    setUpAll(() async {
      Hive.registerAdapters();
      tempDir = Directory.systemTemp.createTempSync('coldchat_chat_view_test');
      Hive.init(tempDir.path);
      await Hive.openBox<dynamic>('Settings');
      await Hive.openBox<dynamic>('AccountSettings');
      await Hive.openBox<dynamic>('TwitchAccounts');
      await Hive.openBox<dynamic>(NicknameRepository.boxName);
      settings = SettingsRepository(Hive.box<dynamic>('Settings'));
    });

    setUp(() async {
      // Without timestamps and badges the user name is the first thing in a message's text.
      await settings.saveMessageAppearance(
        MessageAppearance()
          ..timestamps = false
          ..badges = false,
      );
    });

    tearDownAll(() async {
      await Hive.close();
      tempDir.deleteSync(recursive: true);
    });

    const statusBar = 47.0;

    /// A channel with [count] messages, closed after the test.
    (Channel, List<ChannelMessageChat>) channelWith(int count) {
      final channel = Channel(client: FakeClient(), name: '#ronni');
      addTearDown(channel.close);
      final messages = [for (var i = 0; i < count; i++) _message(i)];
      messages.forEach(channel.channelMessages.add);
      return (channel, messages);
    }

    /// Shows [channel]'s chat like the channel view does (with the status bar as its padding) or like the user card
    /// does (filtered, without padding).
    Future<void> showChat(WidgetTester tester, Channel channel, {bool filtered = false}) async {
      notifications = NotificationsCubit(now: () => DateTime(2026, 11, 21));
      addTearDown(notifications.close);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<SettingsRepository>.value(value: settings),
            Provider<NicknameRepository>.value(
              value: NicknameRepository(Hive.box<dynamic>(NicknameRepository.boxName)),
            ),
            Provider<AccountRepository>.value(
              value: AccountRepository(Hive.box<dynamic>('TwitchAccounts'), Hive.box<dynamic>('AccountSettings')),
            ),
            Provider<Client>.value(value: channel.client),
            BlocProvider<NotificationsCubit>.value(value: notifications),
          ],
          child: MaterialApp(
            theme: ColdChatTheme.build(ColdChatTheme.defaultAccent, Brightness.dark),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(800.0, 600.0),
                padding: EdgeInsets.only(top: statusBar),
                viewPadding: EdgeInsets.only(top: statusBar),
              ),
              child: Material(
                child: filtered
                    ? ChatView(channel: channel, filter: (_) => true)
                    : ChatView(
                        channel: channel,
                        padding: const EdgeInsets.only(top: statusBar),
                      ),
              ),
            ),
          ),
        ),
      );
      // The overlay's height is applied in the frame after it was measured.
      await tester.pump();
    }

    /// Shows a chat of 100 messages, scrolls it all the way up and returns the oldest message.
    Future<Finder> scrollToOldest(WidgetTester tester, {required bool filtered}) async {
      final (channel, messages) = channelWith(100);
      await showChat(tester, channel, filtered: filtered);

      final list = tester.state<ScrollableState>(
        find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
      );
      list.position.jumpTo(list.position.maxScrollExtent);
      await tester.pump();

      final oldest = find.byKey(ObjectKey(messages.first));
      expect(oldest, findsOneWidget);
      return oldest;
    }

    /// Lets the timer that hides the search bar run out, so the test ends without pending timers.
    Future<void> finish(WidgetTester tester) => tester.pump(const Duration(seconds: 10));

    testWidgets('scrolled all the way up, the oldest message is below the search bar and the avatar', (tester) async {
      final oldest = await scrollToOldest(tester, filtered: false);

      final top = tester.getTopLeft(oldest).dy;
      expect(top, greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextField)).dy));
      expect(top, greaterThanOrEqualTo(tester.getBottomLeft(find.byType(AvatarButton)).dy));
      await finish(tester);
    });

    testWidgets('in the user card (filtered, no avatar) the oldest message is below the search bar', (tester) async {
      final oldest = await scrollToOldest(tester, filtered: true);

      expect(find.byType(AvatarButton), findsNothing);
      expect(tester.getTopLeft(oldest).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.byType(TextField)).dy));
      await finish(tester);
    });

    testWidgets('a new message keeps the elements of the messages already shown', (tester) async {
      final (channel, messages) = channelWith(10);
      await showChat(tester, channel);
      final states = {for (final message in messages) message: tester.state(find.byKey(ObjectKey(message)))};

      channel.channelMessages.add(_message(10));
      await tester.pump();

      expect(find.text('Ronni: message 10 ', findRichText: true), findsOneWidget);
      for (final message in messages) {
        expect(tester.state(find.byKey(ObjectKey(message))), same(states[message]));
      }
      await finish(tester);
    });

    testWidgets("a new message doesn't rebuild the messages already shown", (tester) async {
      final (channel, messages) = channelWith(10);
      await showChat(tester, channel);
      final widgets = {for (final message in messages) message: tester.widget(find.byKey(ObjectKey(message)))};

      channel.channelMessages.add(_message(10));
      await tester.pump();

      // The list got the very same widget again, so Flutter didn't build it again.
      for (final message in messages) {
        expect(tester.widget(find.byKey(ObjectKey(message))), same(widgets[message]));
      }
      await finish(tester);
    });

    testWidgets('a tap on a user name opens the user card even when a new message arrives during it', (tester) async {
      final (channel, messages) = channelWith(10);
      await showChat(tester, channel);

      final name = tester.getTopLeft(find.byKey(ObjectKey(messages.last))) + const Offset(16.0, 8.0);
      final gesture = await tester.startGesture(name);
      channel.channelMessages.add(_message(10));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(UserModal), findsOneWidget);
      await finish(tester);
    });

    testWidgets('messages rebuilt in place show their new content after a refresh', (tester) async {
      final (channel, messages) = channelWith(10);
      await showChat(tester, channel);
      expect(find.byType(BlockedChatMessage), findsNothing);

      // Like Channel.rebuildMessages: the message itself changes, then the same messages are emitted again.
      messages.last.blocked = true;
      channel.channelMessages.refresh();
      await tester.pump();

      expect(find.byType(BlockedChatMessage), findsOneWidget);
      await finish(tester);
    });

    testWidgets('the messages shown follow a change of the message appearance', (tester) async {
      final (channel, _) = channelWith(10);
      await showChat(tester, channel);
      expect(find.text('Ronni: message 9 ', findRichText: true), findsOneWidget);

      await tester.runAsync(() => settings.saveMessageAppearance(settings.messageAppearance..timestamps = true));
      await tester.pump();

      expect(find.text('12:09 AM  Ronni: message 9 ', findRichText: true), findsOneWidget);
      await finish(tester);
    });

    testWidgets('back at the bottom, the messages that came in while scrolled up show right away', (tester) async {
      final (channel, _) = channelWith(100);
      await showChat(tester, channel);
      await tester.drag(find.byType(ListView), const Offset(0.0, 300.0));
      await tester.pump();
      final missed = _message(100);
      channel.channelMessages.add(missed);
      await tester.pump();
      expect(find.byKey(ObjectKey(missed)), findsNothing);

      await tester.drag(find.byType(ListView), const Offset(0.0, -600.0));
      await tester.pumpAndSettle();

      expect(find.byKey(ObjectKey(missed)), findsOneWidget);
      await finish(tester);
    });

    group('a jump to a message', () {
      /// Asks for [message] and lets the chat scroll there.
      Future<void> jumpTo(WidgetTester tester, Channel channel, ChannelMessageChat message) async {
        channel.messageJump.request(message);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      bool flashes(WidgetTester tester, ChannelMessageChat message) =>
          tester.widget<ChatMessage>(find.byKey(ObjectKey(message)).hitTestable()).flash;

      testWidgets('scrolls to it from anywhere, also with messages of very different heights', (tester) async {
        final (channel, messages) = channelWith(0);
        for (var i = 0; i < 600; i++) {
          final message = ChannelMessageChat(
            message: irc.Message.fromEvent(
              '@display-name=Ronni;id=long-$i;user-id=1337 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG #ronni '
              ':${'word ' * (i < 300 ? 1 : 120)}',
            ),
            dateTime: DateTime(2026, 11, 20).add(Duration(minutes: i)),
          );
          messages.add(message);
          channel.channelMessages.add(message);
        }
        await showChat(tester, channel);

        for (final i in [0, 599, 150, 450, 10, 300]) {
          await jumpTo(tester, channel, messages[i]);
          expect(flashes(tester, messages[i]), isTrue, reason: 'message $i');
          expect(channel.messageJump.state, isNull);
        }
        await finish(tester);
        expect(flashes(tester, messages[300]), isFalse);
      });

      testWidgets('shows a message newer than the paused chat and clears a search hiding it', (tester) async {
        final (channel, _) = channelWith(100);
        await showChat(tester, channel);
        await tester.drag(find.byType(ListView), const Offset(0.0, 300.0));
        await tester.pump();
        final newer = _message(100);
        channel.channelMessages.add(newer);
        await tester.enterText(find.byType(TextField), 'nothing has this');
        await tester.pump();

        await jumpTo(tester, channel, newer);

        expect(flashes(tester, newer), isTrue);
        // The newest message is at the bottom, where the chat goes on live.
        final next = _message(101);
        channel.channelMessages.add(next);
        await tester.pump();
        expect(find.byKey(ObjectKey(next)), findsOneWidget);
        await finish(tester);
      });

      testWidgets('asked for before the chat is built is done once it is', (tester) async {
        final (channel, messages) = channelWith(200);
        channel.messageJump.request(messages[20]);
        await showChat(tester, channel);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));

        expect(flashes(tester, messages[20]), isTrue);
        // Paused there: a new message doesn't move the chat.
        final top = tester.getTopLeft(find.byKey(ObjectKey(messages[20])));
        channel.channelMessages.add(_message(200));
        await tester.pump();
        expect(tester.getTopLeft(find.byKey(ObjectKey(messages[20]))), top);
        await finish(tester);
      });
    });

    group('an unread mention', () {
      testWidgets('on screen is read right away', (tester) async {
        final (channel, messages) = channelWith(100);
        await showChat(tester, channel);

        notifications.add(messages.last);
        await tester.pump();

        expect(notifications.state.unread, 0);
        expect(notifications.state.mentions, hasLength(1));
        await finish(tester);
      });

      testWidgets('further up stays unread until the chat rests with it on screen', (tester) async {
        final (channel, messages) = channelWith(100);
        await showChat(tester, channel);
        notifications.add(messages[50]);
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);

        // Past it to the very top and back, without stopping there.
        final list = tester.state<ScrollableState>(
          find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
        );
        for (var offset = 0.0; offset < list.position.maxScrollExtent; offset += 200.0) {
          list.position.jumpTo(offset);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);

        channel.messageJump.request(messages[50]);
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(notifications.state.unread, 0);
        await finish(tester);
      });

      testWidgets('that comes in while scrolled up is read once back at the bottom', (tester) async {
        final (channel, _) = channelWith(100);
        await showChat(tester, channel);
        await tester.drag(find.byType(ListView), const Offset(0.0, 300.0));
        await tester.pump(const Duration(seconds: 1));
        final missed = _message(100);
        channel.channelMessages.add(missed);
        notifications.add(missed);
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);

        await tester.drag(find.byType(ListView), const Offset(0.0, -600.0));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 0);
        await finish(tester);
      });

      testWidgets('behind a sheet is read once the sheet is closed', (tester) async {
        final (channel, messages) = channelWith(10);
        await showChat(tester, channel);
        final context = tester.element(find.byType(ChatView));
        unawaited(showModalBottomSheet<void>(context: context, builder: (_) => const SizedBox(height: 100.0)));
        await tester.pumpAndSettle();
        notifications.add(messages.last);
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);

        Navigator.of(context).pop();
        await tester.pumpAndSettle();
        expect(notifications.state.unread, 0);
        await finish(tester);
      });

      testWidgets('that comes in with the app in the background is read on return', (tester) async {
        final (channel, messages) = channelWith(10);
        await showChat(tester, channel);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        notifications.add(messages.last);
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump();
        expect(notifications.state.unread, 0);
        await finish(tester);
      });

      testWidgets("isn't read in the user card", (tester) async {
        final (channel, messages) = channelWith(10);
        await showChat(tester, channel, filtered: true);
        notifications.add(messages.last);
        await tester.pump(const Duration(seconds: 1));
        expect(notifications.state.unread, 1);
        await finish(tester);
      });
    });
  });
}
