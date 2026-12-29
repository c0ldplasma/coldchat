import 'dart:io';

import 'package:coldchat/data/repositories/nickname_repository.dart';
import 'package:coldchat/data/repositories/settings_repository.dart';
import 'package:coldchat/hive_registrar.g.dart';
import 'package:coldchat/l10n/app_localizations.dart';
import 'package:coldchat/theme/coldchat_theme.dart';
import 'package:coldchat/widgets/chat_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:provider/provider.dart';

import '../tmi/channel_message_chat_test.dart' show chat;

late SettingsRepository settings;
late NicknameRepository nicknames;

Widget app(Widget child) => MultiProvider(
  providers: [
    Provider<SettingsRepository>.value(value: settings),
    Provider<NicknameRepository>.value(value: nicknames),
  ],
  child: MaterialApp(
    theme: ColdChatTheme.build(ColdChatTheme.defaultAccent, Brightness.dark),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  ),
);

void main() {
  late Directory tempDir;

  setUpAll(() async {
    Hive.registerAdapters();
    tempDir = Directory.systemTemp.createTempSync('coldchat_chat_message_test');
    Hive.init(tempDir.path);
    settings = await SettingsRepository.open();
    nicknames = await NicknameRepository.open();
    // Without timestamps and badges the user name is the first thing in the message's text.
    await settings.saveMessageAppearance(
      settings.messageAppearance
        ..timestamps = false
        ..badges = false,
    );
  });

  tearDownAll(() async {
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  testWidgets('a tap on the user name that ends after the message was replaced does nothing', (tester) async {
    await tester.pumpWidget(app(ChatMessage(key: const ValueKey(1), message: chat('first'))));

    final name = tester.getTopLeft(find.byType(RichText).first) + const Offset(4.0, 4.0);
    final gesture = await tester.startGesture(name);

    // A pending message replaced by the sent one gets a new element (they're keyed by message), like this.
    await tester.pumpWidget(app(ChatMessage(key: const ValueKey(2), message: chat('second'))));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('shows the nickname of the author as soon as one is set, and the Twitch name once it is removed', (
    tester,
  ) async {
    final message = chat('hello');
    await tester.pumpWidget(app(ChatMessage(message: message)));
    final twitchName = message.user.displayName ?? message.user.login!;
    expect(find.textContaining('$twitchName: ', findRichText: true), findsOneWidget);

    // Real time: a box write started in the test's fake time never finishes.
    await tester.runAsync(() => nicknames.save(userId: message.user.id, login: message.user.login!, nickname: 'Bob'));
    await tester.pump();
    expect(find.textContaining('Bob: ', findRichText: true), findsOneWidget);
    expect(find.textContaining('$twitchName: ', findRichText: true), findsNothing);

    await tester.runAsync(() => nicknames.save(userId: message.user.id, login: message.user.login!, nickname: ''));
    await tester.pump();
    expect(find.textContaining('$twitchName: ', findRichText: true), findsOneWidget);
  });
}
