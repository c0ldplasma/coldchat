import 'dart:async';
import 'dart:io';

import 'package:coldchat/components/modal.dart';
import 'package:coldchat/data/repositories/nickname_repository.dart';
import 'package:coldchat/l10n/app_localizations.dart';
import 'package:coldchat/sheets/nickname.dart';
import 'package:coldchat/sheets/nicknames.dart';
import 'package:coldchat/sheets/user.dart';
import 'package:coldchat/theme/coldchat_theme.dart';
import 'package:coldchat/tmi/client/client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:provider/provider.dart';

import '../tmi/client/fake_client.dart';

void main() {
  late Directory tempDir;
  late NicknameRepository nicknames;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('coldchat_nickname_sheet_test');
    Hive.init(tempDir.path);
    nicknames = await NicknameRepository.open();
  });

  tearDown(() async {
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<void> show(WidgetTester tester, Widget sheet) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<Client>.value(value: FakeClient()),
          Provider<NicknameRepository>.value(value: nicknames),
        ],
        child: MaterialApp(
          theme: ColdChatTheme.build(ColdChatTheme.defaultAccent, Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
        ),
      ),
    );
    unawaited(Modal.show(context: tester.element(find.byType(Scaffold)), child: sheet));
    await tester.pumpAndSettle();
  }

  /// Taps Save in real time, so the box write finishes.
  Future<void> save(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('the user card sets a nickname, without a login, and shows it with the Twitch name', (tester) async {
    await show(tester, const UserModal(login: 'ronni', userId: '1'));
    await tester.tap(find.text('Set nickname'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Bob');
    await tester.pump();
    await save(tester);

    expect(nicknames.nicknameOf(id: '1'), 'Bob');
    expect(find.byType(NicknameModal), findsNothing);
    // In the header and under the action.
    expect(find.text('Bob'), findsNWidgets(2));
    expect(find.textContaining('ronni', findRichText: true), findsWidgets);
  });

  testWidgets('the settings add a nickname by login', (tester) async {
    await show(tester, const NicknamesModal());
    await tester.tap(find.text('New nickname'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Bob');
    await tester.pump();
    // No login yet: nothing is saved.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(NicknameModal), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '@ronni');
    await tester.pump();
    await save(tester);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('ronni'), findsOneWidget);
  });
}
