import 'package:hive_ce/hive.dart';

/// Posts the "For you" feed already showed (by `id-serverId`, with when),
/// so a refresh brings other ones. Kept on this device only.
///
/// Marks are collected and written in batches ([flush]). Without a box they
/// are only kept for as long as this object lives.
class ForYouSeen {
  ForYouSeen([this._box]);

  /// The store on the box opened by [openBox], if it is open.
  factory ForYouSeen.fromOpenBox() =>
      ForYouSeen(Hive.isBoxOpen(boxName) ? Hive.box<int>(boxName) : null);

  static const boxName = 'for_you_seen';

  /// How many posts are remembered; the oldest go first.
  static const limit = 3000;

  /// Marks collected before they are written by themselves.
  static const _batch = 20;

  final Box<int>? _box;
  final _pending = <String, int>{};

  static Future<void> openBox() => Hive.openBox<int>(boxName);

  bool contains(String key) =>
      _pending.containsKey(key) || (_box?.containsKey(key) ?? false);

  void mark(String key, {DateTime? now}) {
    // Hive keys are at most 255 characters.
    if (key.length > 255 || contains(key)) return;
    _pending[key] = (now ?? DateTime.now()).millisecondsSinceEpoch;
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
    final byTime = [...box.keys]
      ..sort((a, b) => (box.get(b) ?? 0).compareTo(box.get(a) ?? 0));
    await box.deleteAll(byTime.skip(limit));
  }
}
