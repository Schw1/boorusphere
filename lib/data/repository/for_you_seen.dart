import 'package:hive_ce/hive.dart';

/// Posts the "For you" feed already showed (by `id-serverId` and, if known,
/// by the md5 of their picture, which is the same on every booru, with
/// when), so a refresh brings other ones. Kept on this device only.
///
/// Marks are collected and written in batches ([flush]). Without a box they
/// are only kept for as long as this object lives.
class ForYouSeen {
  ForYouSeen([this._box]);

  /// The store on the box opened by [openBox], if it is open.
  factory ForYouSeen.fromOpenBox() =>
      ForYouSeen(Hive.isBoxOpen(boxName) ? Hive.box<int>(boxName) : null);

  static const boxName = 'for_you_seen';

  /// How many entries are kept, two for a post with an md5 (so at least
  /// 3000 posts); the oldest go first.
  static const limit = 6000;

  /// Marks collected before they are written by themselves.
  static const _batch = 40;

  final Box<int>? _box;
  final _pending = <String, int>{};

  static Future<void> openBox() => Hive.openBox<int>(boxName);

  static String _md5Key(String md5) => 'md5:$md5';

  bool _has(String key) =>
      _pending.containsKey(key) || (_box?.containsKey(key) ?? false);

  bool contains(String key, {String md5 = ''}) =>
      _has(key) || (md5.isNotEmpty && _has(_md5Key(md5)));

  void mark(String key, {String md5 = '', DateTime? now}) {
    final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
    for (final it in [key, if (md5.isNotEmpty) _md5Key(md5)]) {
      // Hive keys are at most 255 characters.
      if (it.length <= 255 && !_has(it)) _pending[it] = time;
    }
    if (_pending.length >= _batch) flush();
  }

  /// Writes the collected marks.
  Future<void> flush() async {
    final box = _box;
    if (box == null || _pending.isEmpty) return;
    final entries = {..._pending};
    // put first: the keys stay known while the write is under way
    final written = box.putAll(entries);
    _pending.removeWhere((key, _) => entries.containsKey(key));
    await written;
    if (box.length <= limit) return;
    final byTime = [for (final key in box.keys) (key, box.get(key) ?? 0)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    await box.deleteAll(byTime.skip(limit).map((it) => it.$1));
  }
}
