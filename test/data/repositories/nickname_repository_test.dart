import 'dart:io';

import 'package:coldchat/data/repositories/nickname_repository.dart';
import 'package:coldchat/tmi/user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';

void main() {
  late Directory tempDir;
  late NicknameRepository nicknames;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('coldchat_nickname_test');
    Hive.init(tempDir.path);
    nicknames = await NicknameRepository.open();
  });

  tearDown(() async {
    await Hive.close();
    tempDir.deleteSync(recursive: true);
  });

  test('keeps nicknames between launches', () async {
    expect(NicknameRepository.boxName, 'Nicknames');
    await nicknames.save(userId: '1', login: 'Ronni', nickname: 'Bob');
    await Hive.close();
    Hive.init(tempDir.path);
    nicknames = await NicknameRepository.open();
    expect(nicknames.nicknameOf(id: '1'), 'Bob');
    expect(nicknames.nicknames.single.login, 'ronni');
  });

  test('a nickname follows the user id through a rename, and not the login to its next owner', () async {
    await nicknames.save(userId: '1', login: 'ronni', nickname: 'Bob');
    expect(nicknames.nicknameOf(id: '1', login: 'renamed'), 'Bob');
    expect(nicknames.nicknameOf(id: '2', login: 'ronni'), isNull);
    expect(nicknames.nicknameOf(login: 'RONNI'), 'Bob');
  });

  test('nameOf falls back to the display name, then the login', () async {
    await nicknames.save(userId: '1', login: 'ronni', nickname: 'Bob');
    expect(nicknames.nameOf(User(id: '1', login: 'ronni', displayName: 'Ronni')), 'Bob');
    expect(nicknames.nameOf(User(id: '2', login: 'xqc', displayName: 'xQc')), 'xQc');
    expect(nicknames.nameOf(User(id: '2', login: 'xqc', displayName: '')), 'xqc');
    expect(nicknames.nameOf(User(login: 'xqc')), 'xqc');
  });

  test('matches login, display name and nickname, ignoring case', () async {
    await nicknames.save(userId: '1', login: 'ronni', nickname: 'Big Bob');
    final user = User(id: '1', login: 'ronni', displayName: 'ロニ');
    for (final search in ['RON', 'ロ', 'big b', '']) {
      expect(nicknames.matches(user, search), isTrue, reason: search);
    }
    expect(nicknames.matches(user, 'forsen'), isFalse);
  });

  test('tidies spaces, and an empty nickname removes the entry', () async {
    await nicknames.save(userId: '1', login: 'ronni', nickname: '  Big \n Bob ');
    expect(nicknames.nicknameOf(id: '1'), 'Big Bob');
    await nicknames.save(userId: '1', login: 'ronni', nickname: '  ');
    expect(nicknames.nicknames, isEmpty);
  });

  test('lists nicknames by name, and deletes them with or without an id', () async {
    await nicknames.save(userId: '1', login: 'ronni', nickname: 'zed');
    await nicknames.save(login: 'forsen', nickname: 'Bob');
    expect([for (final entry in nicknames.nicknames) entry.nickname], ['Bob', 'zed']);
    for (final entry in nicknames.nicknames) {
      await nicknames.delete(entry);
    }
    expect(nicknames.nicknames, isEmpty);
  });

  test('ignores a stored value that is no nickname', () async {
    await Hive.box<dynamic>(NicknameRepository.boxName).putAll({'1': 'text', '2': <String, Object?>{}});
    expect(nicknames.nicknames, isEmpty);
    expect(nicknames.nicknameOf(id: '1'), isNull);
  });

  test('notifies about changes', () async {
    var changes = 0;
    nicknames.changes.addListener(() => changes++);
    await nicknames.save(userId: '1', login: 'ronni', nickname: 'Bob');
    await pumpEventQueue();
    expect(changes, 1);
  });

  group('entered by login', () {
    test('is stored under the id once Twitch returned it', () async {
      await nicknames.saveByLogin(login: 'Ronni', nickname: 'Bob', findUserId: (_) async => '1');
      expect(nicknames.nicknames.single.userId, '1');
      expect(nicknames.nicknameOf(id: '1', login: 'renamed'), 'Bob');
    });

    test('works by login while the id is unknown, until a nickname is saved with it', () async {
      await nicknames.saveByLogin(login: 'ronni', nickname: 'Bob', findUserId: (_) async => null);
      expect(nicknames.nicknameOf(id: '1', login: 'ronni'), 'Bob');
      await nicknames.save(userId: '1', login: 'ronni', nickname: 'Rob');
      expect(nicknames.nicknames.single.nickname, 'Rob');
    });

    test('changes the nickname the user already has', () async {
      await nicknames.save(userId: '1', login: 'ronni', nickname: 'Bob');
      await nicknames.saveByLogin(login: 'ronni', nickname: 'Rob', findUserId: (_) async => fail('the id is known'));
      expect(nicknames.nicknames.single.nickname, 'Rob');
      expect(nicknames.nicknames.single.userId, '1');
    });

    test('stays removed when it was removed during the lookup', () async {
      await nicknames.saveByLogin(
        login: 'ronni',
        nickname: 'Bob',
        findUserId: (_) async {
          await nicknames.delete(nicknames.nicknames.single);
          return '1';
        },
      );
      expect(nicknames.nicknames, isEmpty);
    });
  });
}
