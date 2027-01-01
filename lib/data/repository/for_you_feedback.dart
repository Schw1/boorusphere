import 'dart:convert';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// What the user wants from a tag in the "For you" feed: searched more
/// often, less often, or never (and its posts left out of the feed).
enum ForYouTagChoice { more, less, never }

/// What the user told the "For you" feed: how much of a tag they want,
/// posts they liked (thumbs up: they count like favorites) and posts they
/// are not interested in (left out; kept with their tags, so they count
/// against those tags). Kept on this device in Hive boxes, and in backups
/// with the settings.
class ForYouFeedback {
  ForYouFeedback(this._tags, this._hidden, this._liked);

  /// The store on the boxes opened by [openBoxes].
  factory ForYouFeedback.fromOpenBoxes() => ForYouFeedback(
    Hive.box<int>(tagsBoxName),
    Hive.box<String>(hiddenBoxName),
    Hive.box<String>(likedBoxName),
  );

  static const tagsBoxName = 'for_you_tags';
  static const hiddenBoxName = 'for_you_hidden';
  static const likedBoxName = 'for_you_liked';

  /// How many hidden posts are kept; the oldest go first.
  static const hiddenLimit = 500;

  /// How many liked posts are kept; the oldest go first.
  static const likedLimit = 1000;

  /// Backup entry (`for_you.json`), with the settings.
  static const backupKey = 'for_you';

  final Box<int> _tags;
  final Box<String> _hidden;
  final Box<String> _liked;

  /// Changes whenever the feedback changes, so open screens can update.
  final changes = ValueNotifier(0);

  /// Opens the boxes; call once at startup, before [fromOpenBoxes].
  static Future<void> openBoxes() async {
    await Hive.openBox<int>(tagsBoxName);
    await Hive.openBox<String>(hiddenBoxName);
    await Hive.openBox<String>(likedBoxName);
  }

  static const _values = {
    ForYouTagChoice.more: 1,
    ForYouTagChoice.less: -1,
    ForYouTagChoice.never: -2,
  };

  static ForYouTagChoice? _choiceOf(Object? value) => _values.entries
      .where((it) => it.value == value)
      .map((it) => it.key)
      .firstOrNull;

  ForYouTagChoice? choiceOf(String tag) =>
      _choiceOf(_tags.get(tag.trim().toLowerCase()));

  /// Sets what the user wants from [tag]; null forgets it.
  Future<void> setTag(String tag, ForYouTagChoice? choice) async {
    final key = tag.trim().toLowerCase();
    // Hive keys are at most 255 characters.
    if (key.isEmpty || key.length > 255) return;
    if (choice == null) {
      await _tags.delete(key);
    } else {
      await _tags.put(key, _values[choice]!);
    }
    changes.value++;
  }

  /// Tags with [choice], sorted.
  List<String> tagsWith(ForYouTagChoice choice) {
    final value = _values[choice];
    return [
      for (final key in _tags.keys)
        if (key is String && _tags.get(key) == value) key,
    ]..sort();
  }

  /// Marks [posts] as not interesting: the feed leaves them out, and their
  /// tags count against those tags. A thumbs up of theirs is taken back.
  Future<void> hide(Iterable<Post> posts, {DateTime? now}) async {
    final time = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final entries = {
      for (final post in posts)
        ForYou.keyOf(post): jsonEncode({
          'time': time,
          'tags': ForYou.tagsOf(post).toList(),
        }),
    };
    if (entries.isEmpty) return;
    await _liked.deleteAll(entries.keys);
    await _hidden.putAll(entries);
    await _trim(_hidden, hiddenLimit);
    changes.value++;
  }

  /// Takes back [hide] for [post].
  Future<void> unhide(Post post) async {
    await _hidden.delete(ForYou.keyOf(post));
    changes.value++;
  }

  bool isHidden(Post post) => _hidden.containsKey(ForYou.keyOf(post));

  /// Thumbs up: [post] counts for the feed like a favorite, without being
  /// one. Takes back a [hide] of it.
  Future<void> like(Post post, {DateTime? now}) async {
    final key = ForYou.keyOf(post);
    await _hidden.delete(key);
    await _liked.put(
      key,
      jsonEncode({
        'time': (now ?? DateTime.now()).millisecondsSinceEpoch,
        'post': post.toJson(),
      }),
    );
    await _trim(_liked, likedLimit);
    changes.value++;
  }

  /// Takes back [like] for [post].
  Future<void> unlike(Post post) async {
    await _liked.delete(ForYou.keyOf(post));
    changes.value++;
  }

  bool isLiked(Post post) => _liked.containsKey(ForYou.keyOf(post));

  int get likedCount => _liked.length;

  /// The posts with a thumbs up and when (0: unknown), newest first.
  List<({Post post, int time})> likedPosts() {
    final entries = <({Post post, int time})>[];
    for (final raw in _liked.values) {
      final entry = _decodeLiked(raw);
      if (entry != null) entries.add(entry);
    }
    return entries..sort((a, b) => b.time.compareTo(a.time));
  }

  /// Forgets every thumbs up.
  Future<void> clearLiked() async {
    await _liked.clear();
    changes.value++;
  }

  static ({Post post, int time})? _decodeLiked(String? raw) {
    try {
      final map = jsonDecode(raw ?? '');
      if (map is! Map || map['post'] is! Map) return null;
      final time = map['time'];
      return (
        post: Post.fromJson(Map<String, dynamic>.from(map['post'])),
        time: time is int ? time : 0,
      );
    } catch (_) {
      return null;
    }
  }

  static int _timeOf(String? raw) {
    try {
      final map = jsonDecode(raw ?? '');
      if (map is Map && map['time'] is int) return map['time'] as int;
    } catch (_) {
      // broken: oldest
    }
    return 0;
  }

  /// Keeps the newest [limit] entries of [box].
  static Future<void> _trim(Box<String> box, int limit) async {
    if (box.length <= limit) return;
    final byTime = [
      for (final key in box.keys) (key: key, time: _timeOf(box.get(key))),
    ]..sort((a, b) => b.time.compareTo(a.time));
    await box.deleteAll(byTime.skip(limit).map((it) => it.key));
  }

  Iterable<({String key, int time, List<String> tags})> _hiddenEntries() sync* {
    for (final key in _hidden.keys) {
      if (key is! String) continue;
      final entry = _decode(_hidden.get(key));
      yield (key: key, time: entry.time, tags: entry.tags);
    }
  }

  static ({int time, List<String> tags}) _decode(String? raw) {
    try {
      final map = jsonDecode(raw ?? '');
      if (map is Map) {
        final time = map['time'];
        final tags = map['tags'];
        return (
          time: time is int ? time : 0,
          tags: tags is List ? tags.whereType<String>().toList() : const [],
        );
      }
    } catch (_) {
      // a broken entry still hides its post, but counts no tags
    }
    return (time: 0, tags: const []);
  }

  /// Keys ([ForYou.keyOf]) of the posts marked as not interesting.
  Set<String> get hiddenKeys => {
    for (final key in _hidden.keys)
      if (key is String) key,
  };

  int get hiddenCount => _hidden.length;

  /// Shows the posts marked as not interesting again.
  Future<void> clearHidden() async {
    await _hidden.clear();
    changes.value++;
  }

  /// Everything the feed takes into account, as one [ForYouTaste].
  ForYouTaste taste() {
    final disliked = <String, int>{};
    var dislikedPosts = 0;
    for (final entry in _hiddenEntries()) {
      // a broken entry has no tags: it counts for nothing
      if (entry.tags.isEmpty) continue;
      dislikedPosts++;
      for (final tag in entry.tags) {
        disliked[tag] = (disliked[tag] ?? 0) + 1;
      }
    }
    return ForYouTaste(
      more: tagsWith(ForYouTagChoice.more).toSet(),
      less: tagsWith(ForYouTagChoice.less).toSet(),
      never: tagsWith(ForYouTagChoice.never).toSet(),
      disliked: disliked,
      dislikedPosts: dislikedPosts,
    );
  }

  Map<String, Object> export() => {
    'tags': {
      for (final key in _tags.keys)
        if (key is String) key: _tags.get(key) ?? 0,
    },
    'hidden': {
      for (final key in _hidden.keys)
        if (key is String) key: _decode(_hidden.get(key)).tags,
    },
    'liked': [
      for (final raw in _liked.values)
        if (_decodeLiked(raw) case final entry?)
          {'time': entry.time, 'post': entry.post.toJson()},
    ],
  };

  /// Adds [export]ed feedback to the one here; a tag set here too takes
  /// the backup's choice.
  Future<void> import(Object? data) async {
    if (data is! Map) return;
    final tags = data['tags'];
    if (tags is Map) {
      await _tags.putAll({
        for (final MapEntry(:key, :value) in tags.entries)
          if (key is String &&
              key.isNotEmpty &&
              key.length <= 255 &&
              _choiceOf(value) != null)
            key: value as int,
      });
    }
    final hidden = data['hidden'];
    if (hidden is Map) {
      final time = DateTime.now().millisecondsSinceEpoch;
      await _hidden.putAll({
        for (final MapEntry(:key, :value) in hidden.entries)
          if (key is String && key.isNotEmpty && key.length <= 255)
            key: jsonEncode({
              'time': time,
              'tags': value is List ? value.whereType<String>().toList() : [],
            }),
      });
      await _trim(_hidden, hiddenLimit);
    }
    final liked = data['liked'];
    if (liked is List) {
      final entries = <String, String>{};
      for (final item in liked) {
        final entry = _decodeLiked(jsonEncode(item));
        if (entry == null) continue;
        final key = ForYou.keyOf(entry.post);
        if (_hidden.containsKey(key)) continue;
        entries[key] = jsonEncode({
          'time': entry.time,
          'post': entry.post.toJson(),
        });
      }
      await _liked.putAll(entries);
      await _trim(_liked, likedLimit);
    }
    changes.value++;
  }
}
