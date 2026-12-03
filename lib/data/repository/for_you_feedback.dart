import 'dart:convert';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// What the user wants from a tag in the "For you" feed.
enum ForYouTagChoice { more, less }

/// What the user told the "For you" feed: tags they want more of or that
/// it should not search for, and posts they are not interested in (kept
/// with their tags, so they count against those tags). Kept on this device
/// in two Hive boxes, and in backups with the settings.
class ForYouFeedback {
  ForYouFeedback(this._tags, this._hidden);

  /// The store on the boxes opened by [openBoxes].
  factory ForYouFeedback.fromOpenBoxes() => ForYouFeedback(
    Hive.box<int>(tagsBoxName),
    Hive.box<String>(hiddenBoxName),
  );

  static const tagsBoxName = 'for_you_tags';
  static const hiddenBoxName = 'for_you_hidden';

  /// How many hidden posts are kept; the oldest go first.
  static const hiddenLimit = 500;

  /// Backup entry (`for_you.json`), with the settings.
  static const backupKey = 'for_you';

  final Box<int> _tags;
  final Box<String> _hidden;

  /// Changes whenever the feedback changes, so open screens can update.
  final changes = ValueNotifier(0);

  /// Opens the boxes; call once at startup, before [fromOpenBoxes].
  static Future<void> openBoxes() async {
    await Hive.openBox<int>(tagsBoxName);
    await Hive.openBox<String>(hiddenBoxName);
  }

  static const _more = 1;
  static const _less = -1;

  ForYouTagChoice? choiceOf(String tag) => switch (_tags.get(tag)) {
    _more => ForYouTagChoice.more,
    _less => ForYouTagChoice.less,
    _ => null,
  };

  /// Sets what the user wants from [tag]; null forgets it.
  Future<void> setTag(String tag, ForYouTagChoice? choice) async {
    final key = tag.trim().toLowerCase();
    // Hive keys are at most 255 characters.
    if (key.isEmpty || key.length > 255) return;
    if (choice == null) {
      await _tags.delete(key);
    } else {
      await _tags.put(key, choice == ForYouTagChoice.more ? _more : _less);
    }
    changes.value++;
  }

  /// Tags with [choice], sorted.
  List<String> tagsWith(ForYouTagChoice choice) {
    final value = choice == ForYouTagChoice.more ? _more : _less;
    return [
      for (final key in _tags.keys)
        if (key is String && _tags.get(key) == value) key,
    ]..sort();
  }

  /// Marks [posts] as not interesting: the feed leaves them out, and their
  /// tags count against those tags.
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
    await _hidden.putAll(entries);
    await _trim();
    changes.value++;
  }

  Future<void> _trim() async {
    if (_hidden.length <= hiddenLimit) return;
    final byTime = _hiddenEntries().toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    await _hidden.deleteAll(byTime.skip(hiddenLimit).map((it) => it.key));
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
    for (final entry in _hiddenEntries()) {
      for (final tag in entry.tags) {
        disliked[tag] = (disliked[tag] ?? 0) + 1;
      }
    }
    return ForYouTaste(
      more: tagsWith(ForYouTagChoice.more).toSet(),
      less: tagsWith(ForYouTagChoice.less).toSet(),
      disliked: disliked,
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
              (value == _more || value == _less))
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
      await _trim();
    }
    changes.value++;
  }
}
