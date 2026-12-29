import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';

import '../../tmi/user.dart';
import 'box_changes.dart';

/// The name the user gave a chatter, shown to them instead of the chatter's Twitch name.
class Nickname {
  /// Null when the nickname was entered by login and Twitch couldn't be asked for the id.
  final String? userId;

  /// Lowercase, as of when the nickname was saved.
  final String login;
  final String nickname;

  const Nickname({required this.userId, required this.login, required this.nickname});

  /// Reads a stored map, or returns null when [value] isn't one.
  static Nickname? fromStored(Object? value) {
    if (value is! Map) return null;
    final userId = value['userId'];
    final login = value['login'];
    final nickname = value['nickname'];
    if (login is! String || nickname is! String) return null;
    return Nickname(userId: userId is String ? userId : null, login: login, nickname: nickname);
  }

  Map<String, Object?> toStored() => {'userId': userId, 'login': login, 'nickname': nickname};
}

/// The nicknames given to users (box `Nicknames`). Stored under the user id, so a nickname stays when the user changes
/// their Twitch name, or under `login:<login>` as long as the id isn't known.
class NicknameRepository {
  static const String boxName = 'Nicknames';

  /// The longest nickname the nickname sheet accepts.
  static const int maxLength = 50;

  final Box<dynamic> _box;

  /// Takes the open `Nicknames` box; [open] opens it.
  NicknameRepository(this._box);

  static Future<NicknameRepository> open() async => NicknameRepository(await Hive.openBox<dynamic>(boxName));

  static String _loginKey(String login) => 'login:${login.toLowerCase()}';

  late final Listenable changes = BoxChanges(_box);

  /// All nicknames, sorted by nickname.
  List<Nickname> get nicknames =>
      _box.values.map(Nickname.fromStored).nonNulls.sortedBy((entry) => entry.nickname.toLowerCase());

  Nickname? _find({String? id, String? login}) {
    if (id != null) {
      final byId = Nickname.fromStored(_box.get(id));
      if (byId != null) return byId;
    }
    if (login == null) return null;
    final byLogin = Nickname.fromStored(_box.get(_loginKey(login)));
    if (byLogin != null || id != null) return byLogin;
    // Only without an id: with one, an entry of another id is someone who had this login before.
    return _box.values
        .map(Nickname.fromStored)
        .nonNulls
        .firstWhereOrNull((entry) => entry.login == login.toLowerCase());
  }

  /// The nickname of the user with this [id] or, for a nickname without an id, this [login]. Null without one.
  String? nicknameOf({String? id, String? login}) => _find(id: id, login: login)?.nickname;

  /// What to call [user]: their nickname, or their Twitch name without one.
  String nameOf(User user) {
    final nickname = nicknameOf(id: user.id, login: user.login);
    if (nickname != null) return nickname;
    final displayName = user.displayName;
    return displayName == null || displayName.isEmpty ? user.login ?? '' : displayName;
  }

  /// Whether [user]'s login, display name or nickname contains [search], ignoring case.
  bool matches(User user, String search) {
    final lower = search.toLowerCase();
    return [
      user.login,
      user.displayName,
      nicknameOf(id: user.id, login: user.login),
    ].nonNulls.any((name) => name.toLowerCase().contains(lower));
  }

  /// Calls the user [nickname] from now on. An empty [nickname] removes the one they have.
  Future<void> save({String? userId, required String login, required String nickname}) async {
    final name = nickname.trim().replaceAll(RegExp(r'\s+'), ' ');
    final id = userId ?? _find(login: login)?.userId;
    if (name.isEmpty) {
      return _box.deleteAll([?id, _loginKey(login)]);
    }
    final entry = Nickname(userId: id, login: login.toLowerCase(), nickname: name);
    await _box.put(id ?? _loginKey(login), entry.toStored());
    if (id != null) await _box.delete(_loginKey(login));
  }

  /// Saves a nickname entered by [login] right away, and stores it under the id [findUserId] returns once that is known.
  Future<void> saveByLogin({
    required String login,
    required String nickname,
    required Future<String?> Function(String login) findUserId,
  }) async {
    await save(login: login, nickname: nickname);
    if (_box.get(_loginKey(login)) == null) return;
    final userId = await findUserId(login);
    // Read again: it may have been changed or removed in the meantime.
    final entry = Nickname.fromStored(_box.get(_loginKey(login)));
    if (userId == null || entry == null) return;
    await save(userId: userId, login: login, nickname: entry.nickname);
  }

  Future<void> delete(Nickname entry) => _box.delete(entry.userId ?? _loginKey(entry.login));
}
