import 'package:hive_ce/hive.dart';

/// Which searched tags brought the posts the "For you" feed showed (by
/// `id-serverId`), so it can tell which tags find things the user likes.
/// Kept on this device only; without a box for as long as this object lives.
class ForYouSources {
  ForYouSources([this._box]);

  /// The store on the box opened by [openBox], if it is open.
  factory ForYouSources.fromOpenBox() =>
      ForYouSources(Hive.isBoxOpen(boxName) ? Hive.box<String>(boxName) : null);

  static const boxName = 'for_you_sources';

  /// How many posts are remembered; the oldest go first.
  static const limit = 3000;

  /// Entries collected before they are written by themselves.
  static const _batch = 20;

  final Box<String>? _box;
  final _pending = <String, String>{};

  static Future<void> openBox() => Hive.openBox<String>(boxName);

  String? _raw(String key) => _pending[key] ?? _box?.get(key);

  /// The tags [key] was found with.
  List<String> tagsOf(String key) =>
      _raw(key)?.split('\n').skip(1).toList() ?? const [];

  void record(String key, List<String> tags, {DateTime? now}) {
    // Hive keys are at most 255 characters.
    if (key.length > 255 || tags.isEmpty || _raw(key) != null) return;
    final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
    _pending[key] = [time, ...tags].join('\n');
    if (_pending.length >= _batch) flush();
  }

  /// For each tag, how many of the [liked] posts were found with it.
  Map<String, int> hits(Set<String> liked) {
    final result = <String, int>{};
    for (final key in liked) {
      for (final tag in tagsOf(key)) {
        result[tag] = (result[tag] ?? 0) + 1;
      }
    }
    return result;
  }

  /// Writes the collected entries.
  Future<void> flush() async {
    final box = _box;
    if (box == null || _pending.isEmpty) return;
    final entries = {..._pending};
    final written = box.putAll(entries);
    _pending.removeWhere((key, _) => entries.containsKey(key));
    await written;
    if (box.length <= limit) return;
    int timeOf(Object? key) =>
        int.tryParse(box.get(key)?.split('\n').first ?? '') ?? 0;
    final byTime = [...box.keys]
      ..sort((a, b) => timeOf(b).compareTo(timeOf(a)));
    await box.deleteAll(byTime.skip(limit));
  }
}
