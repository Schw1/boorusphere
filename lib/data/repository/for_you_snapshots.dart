import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// The last "For you" feed of each server choice and the one before it, so
/// they are still there when the page is opened again, also after the app
/// was closed. Kept on this device only; without a box for as long as this
/// object lives.
class ForYouSnapshots {
  ForYouSnapshots([this._box]);

  /// The store on the box opened by [openBox], if it is open.
  factory ForYouSnapshots.fromOpenBox() => ForYouSnapshots(
    Hive.isBoxOpen(boxName) ? Hive.box<String>(boxName) : null,
  );

  static const boxName = 'for_you_feeds';

  /// Server choices whose feeds are kept; the ones not used the longest go
  /// first.
  static const limit = 5;

  final Box<String>? _box;
  final _memory = <String, String>{};

  /// A feed is written anew each time and takes up to some 100 KB, so the
  /// file is tidied up sooner than usual.
  static Future<void> openBox() => Hive.openBox<String>(
    boxName,
    compactionStrategy: (entries, deleted) => deleted > 5,
  );

  static String _key(String target, {required bool previous}) =>
      previous ? 'previous\n$target' : 'current\n$target';

  Map<String, dynamic>? read(String target, {bool previous = false}) {
    final key = _key(target, previous: previous);
    final raw = _box == null ? _memory[key] : _box.get(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('ForYouSnapshots.read: $e');
      return null;
    }
  }

  /// Keeps [feed] (or forgets it, if null).
  Future<void> write(
    String target,
    Map<String, dynamic>? feed, {
    bool previous = false,
    DateTime? now,
  }) async {
    final key = _key(target, previous: previous);
    // Hive keys are at most 255 characters.
    if (key.length > 255) return;
    final raw = feed == null
        ? null
        : jsonEncode({
            ...feed,
            'savedAt': (now ?? DateTime.now()).millisecondsSinceEpoch,
          });
    final box = _box;
    if (box == null) {
      raw == null ? _memory.remove(key) : _memory[key] = raw;
      return;
    }
    await (raw == null ? box.delete(key) : box.put(key, raw));
    await _trim(box);
  }

  static Future<void> _trim(Box<String> box) async {
    final targets = {
      for (final key in box.keys.whereType<String>()) _targetOf(key),
    };
    if (targets.length <= limit) return;
    int savedAt(String target) {
      try {
        final raw = box.get(_key(target, previous: false));
        final map = jsonDecode(raw ?? '');
        return map is Map && map['savedAt'] is int ? map['savedAt'] as int : 0;
      } catch (_) {
        return 0;
      }
    }

    final byTime = [for (final it in targets) (it, savedAt(it))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    await box.deleteAll([
      for (final (target, _) in byTime.skip(limit)) ...[
        _key(target, previous: false),
        _key(target, previous: true),
      ],
    ]);
  }

  static String _targetOf(String key) => key.substring(key.indexOf('\n') + 1);
}
