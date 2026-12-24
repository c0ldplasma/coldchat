import 'package:hive_ce/hive_ce.dart';

/// A mention as it's kept between launches.
class StoredMention {
  final String id;

  /// The IRC line of the message, which it's built from again.
  final String raw;
  final DateTime sentAt;
  final bool unread;

  const StoredMention({required this.id, required this.raw, required this.sentAt, required this.unread});
}

/// The mentions in the bell's list (box `Mentions`: message id → its IRC line, when it was sent and whether it's
/// unread), so they're still there on the next launch. `NotificationsCubit` decides what is kept.
class MentionRepository {
  static const String boxName = 'Mentions';
  static const String _raw = 'raw';
  static const String _sentAt = 'sentAt';
  static const String _unread = 'unread';

  final Box<dynamic> _box;

  /// Takes the open `Mentions` box; [open] opens it.
  MentionRepository(this._box);

  static Future<MentionRepository> open() async => MentionRepository(await Hive.openBox<dynamic>(boxName));

  /// The stored mentions, oldest first.
  List<StoredMention> load() {
    final mentions = <StoredMention>[];
    for (final MapEntry(:key, :value) in _box.toMap().entries) {
      if (value case {_raw: final String raw, _sentAt: final int sentAt, _unread: final bool unread}) {
        mentions.add(
          StoredMention(
            id: '$key',
            raw: raw,
            sentAt: DateTime.fromMillisecondsSinceEpoch(sentAt),
            unread: unread,
          ),
        );
      }
    }
    return mentions..sort((a, b) => a.sentAt.compareTo(b.sentAt));
  }

  /// Makes [mentions] the stored ones, writing only what changed.
  Future<void> save(List<StoredMention> mentions) async {
    final ids = {for (final mention in mentions) mention.id};
    final removed = [
      for (final key in _box.keys)
        if (!ids.contains(key)) key,
    ];
    final changed = <String, Map<String, dynamic>>{};
    for (final mention in mentions) {
      final stored = _box.get(mention.id);
      if (stored is Map && stored[_unread] == mention.unread) continue;
      changed[mention.id] = {
        _raw: mention.raw,
        _sentAt: mention.sentAt.millisecondsSinceEpoch,
        _unread: mention.unread,
      };
    }
    await Future.wait([
      if (removed.isNotEmpty) _box.deleteAll(removed),
      if (changed.isNotEmpty) _box.putAll(changed),
    ]);
  }
}
