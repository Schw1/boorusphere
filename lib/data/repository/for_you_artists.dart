import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// An artist whose new posts the user wants to see: chosen ([followed]), or
/// because they like several of their posts.
typedef FeedArtist = ({String name, bool followed});

/// What the user chose for an artist.
enum ArtistChoice { follow, hide }

/// The artists of the "For you" page: which ones the user follows or hid,
/// and up to which post they have seen each. The choices are in backups
/// with the settings, the rest is kept on this device only.
class ForYouArtists {
  ForYouArtists(this._choices, this._seen);

  /// The store on the boxes opened by [openBoxes].
  factory ForYouArtists.fromOpenBoxes() =>
      ForYouArtists(Hive.box<int>(choicesBoxName), Hive.box<int>(seenBoxName));

  static const choicesBoxName = 'for_you_artists';
  static const seenBoxName = 'for_you_artists_seen';

  /// Backup entry (`for_you_artists.json`), with the settings.
  static const backupKey = 'for_you_artists';

  final Box<int> _choices;
  final Box<int> _seen;

  /// Changes whenever a choice changes, so open screens can update.
  final changes = ValueNotifier(0);

  /// Opens the boxes; call once at startup, before [fromOpenBoxes].
  static Future<void> openBoxes() async {
    await Hive.openBox<int>(choicesBoxName);
    await Hive.openBox<int>(seenBoxName);
  }

  /// Artists the user likes this many posts of are shown by themselves.
  static const minLiked = 2;

  /// How many of those at most, the best liked ones.
  static const maxLiked = 20;

  /// Artist tags that name nobody.
  static const _nobody = {
    'artist_request',
    'artist_name',
    'anonymous_artist',
    'avoid_posting',
    'banned_artist',
    'conditional_dnp',
    'epilepsy_warning',
    'sound_warning',
    'third-party_edit',
    'unknown_artist',
  };

  static const _values = {ArtistChoice.follow: 1, ArtistChoice.hide: -1};

  static ArtistChoice? _choiceOf(Object? value) => _values.entries
      .where((it) => it.value == value)
      .map((it) => it.key)
      .firstOrNull;

  /// Artists are tags: without spaces around or in them.
  static String normalize(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');

  /// Hive keys are at most 255 characters.
  static bool _isKey(String key) => key.isNotEmpty && key.length <= 255;

  ArtistChoice? choiceOf(String name) =>
      _choiceOf(_choices.get(normalize(name)));

  /// Sets what the user wants from [name]; null leaves it to their likes.
  Future<void> choose(String name, ArtistChoice? choice) async {
    final key = normalize(name);
    if (!_isKey(key)) return;
    if (choice == null) {
      await _choices.delete(key);
    } else {
      await _choices.put(key, _values[choice]!);
    }
    changes.value++;
  }

  /// Artists with [choice], sorted.
  List<String> chosen(ArtistChoice choice) => [
    for (final key in _choices.keys)
      if (key is String && _choiceOf(_choices.get(key)) == choice) key,
  ]..sort();

  /// The artists of [post], as far as the booru names them.
  static Set<String> artistsOf(Post post) => {
    for (final tag in post.tagsArtist)
      if (normalize(tag) case final name
          when name.isNotEmpty && !_nobody.contains(name))
        name,
  };

  /// The artists to show new posts of: those the user follows, then those
  /// of the [posts] they like (by [weightOf], see [ForYou.recency]), best
  /// liked first. [exclude]d ones are left out unless followed.
  List<FeedArtist> pick(
    Iterable<Post> posts, {
    double Function(Post post)? weightOf,
    Set<String> exclude = const {},
  }) {
    final followed = chosen(ArtistChoice.follow);
    final skipped = {...followed, ...chosen(ArtistChoice.hide), ...exclude};
    final counts = <String, int>{};
    final weights = <String, double>{};
    for (final post in {for (final it in posts) ForYou.keyOf(it): it}.values) {
      for (final name in artistsOf(post)) {
        if (skipped.contains(name)) continue;
        counts[name] = (counts[name] ?? 0) + 1;
        weights[name] = (weights[name] ?? 0) + (weightOf?.call(post) ?? 1);
      }
    }
    final liked =
        [
          for (final MapEntry(:key, :value) in counts.entries)
            if (value >= minLiked) key,
        ]..sort((a, b) {
          final byWeight = weights[b]!.compareTo(weights[a]!);
          return byWeight != 0 ? byWeight : a.compareTo(b);
        });
    return [
      for (final name in followed) (name: name, followed: true),
      for (final name in liked.take(maxLiked)) (name: name, followed: false),
    ];
  }

  static String _seenKey(String serverId, String name) => '$serverId\n$name';

  /// The newest post of [name] on the server the user has seen, null if
  /// they never looked.
  int? seenUpTo(String serverId, String name) =>
      _seen.get(_seenKey(serverId, name));

  /// Remembers the newest post seen of each artist on the server.
  Future<void> markSeen(String serverId, Map<String, int> newest) =>
      _seen.putAll({
        for (final MapEntry(key: name, value: id) in newest.entries)
          if (_isKey(_seenKey(serverId, name)) &&
              id > (seenUpTo(serverId, name) ?? -1))
            _seenKey(serverId, name): id,
      });

  Map<String, int> export() => {
    for (final key in _choices.keys)
      if (key is String) key: _choices.get(key) ?? 0,
  };

  /// Adds [export]ed choices to the ones here; for an artist in both, the
  /// backup's choice counts.
  Future<void> import(Object? data) async {
    if (data is! Map) return;
    await _choices.putAll({
      for (final MapEntry(:key, :value) in data.entries)
        if (key is String && _isKey(normalize(key)) && _choiceOf(value) != null)
          normalize(key): value as int,
    });
    changes.value++;
  }
}
