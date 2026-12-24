import 'dart:io';

import 'package:coldchat/data/notifications_cubit.dart';
import 'package:coldchat/data/repositories/account_repository.dart';
import 'package:coldchat/l10n/app_localizations.dart';
import 'package:coldchat/sheets/notifications.dart';
import 'package:coldchat/theme/coldchat_theme.dart';
import 'package:coldchat/widgets/avatar_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:provider/provider.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('coldchat_avatar_button_test');
    Hive.init(tempDir.path);
    await Hive.openBox<dynamic>('AccountSettings');
    await Hive.openBox<dynamic>('TwitchAccounts');
  });

  tearDownAll(() async {
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  testWidgets('tapping the unread badge opens the notifications', (tester) async {
    final notifications = NotificationsCubit();
    addTearDown(notifications.close);
    // The list itself needs the chat's providers, so it's only checked that it opens.
    notifications.emit(_TwelveUnread());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AccountRepository>.value(
            value: AccountRepository(Hive.box<dynamic>('TwitchAccounts'), Hive.box<dynamic>('AccountSettings')),
          ),
          BlocProvider<NotificationsCubit>.value(value: notifications),
        ],
        child: MaterialApp(
          theme: ColdChatTheme.build(ColdChatTheme.defaultAccent, Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Center(child: AvatarButton()),
        ),
      ),
    );

    // The badge itself isn't the hit target, the pill below it is.
    await tester.tapAt(tester.getCenter(find.text('12')));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsModal), findsOneWidget);
    expect(notifications.state.unread, 0);
  });
}

/// 12 unread mentions, without the messages.
class _TwelveUnread extends NotificationsCubitState {
  _TwelveUnread() : super(const []);

  @override
  int get unread => 12;
}
