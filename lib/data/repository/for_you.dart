import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';

/// What the user told the feed: tags they want more of ([more]), tags it
/// should not search for ([less]), and the tags of posts they marked as
/// not interesting ([disliked], by how many of those posts have each).
class ForYouTaste {
  const ForYouTaste({
    this.more = const {},
    this.less = const {},
    this.disliked = const {},
  });

  final Set<String> more;
  final Set<String> less;
  final Map<String, int> disliked;

  static const none = ForYouTaste();
}

/// The "For you" feed: which tags interest the user, judged by the posts
/// they favorited or sent to Monbooru, and how the searches for them are
/// mixed into one feed.
class ForYou {
  ForYou._();

  /// Tags about the file or the site rather than what's in it.
  static const ignored = {
    'highres',
    'absurdres',
    'incredibly_absurdres',
    'lowres',
    'commentary',
    'commentary_request',
    'english_commentary',
    'symbol-only_commentary',
    'translated',
    'partially_translated',
    'check_translation',
    'translation_request',
    'tagme',
    'artist_request',
    'source_request',
    'character_request',
    'copyright_request',
    'bad_id',
    'bad_pixiv_id',
    'bad_twitter_id',
    'md5_mismatch',
    'duplicate',
    'jpeg_artifacts',
    'third-party_edit',
    'revision',
    'alternate_version_available',
    'animated',
    'video',
    'sound',
    'webm',
    'mp4',
    'gif',
    'audio',
    'ai-generated',
    'ai-assisted',
    'large_filesize',
  };

  /// Same as `Post.viewId` (presentation layer).
  static String keyOf(Post post) => '${post.id}-${post.serverId}';

  /// A tag only counts from this many posts on.
  static const minCount = 2;

  /// With at least [_commonSample] posts, tags in more than [_commonShare]
  /// of them (1girl, solo …) say little and are left out.
  static const _commonSample = 8;
  static const _commonShare = 0.6;

  /// Tags of one post as they count: no ratings, nhentai's quoted
  /// `tag:"…"` forms or `tag:x` doubles of a bare `x`, no [ignored].
  static Set<String> tagsOf(Post post) {
    final all = post.tags.map((it) => it.trim().toLowerCase()).toSet();
    return {
      for (final tag in all)
        if (tag.isNotEmpty &&
            !tag.contains('"') &&
            !tag.startsWith('rating:') &&
            !ignored.contains(tag) &&
            !(tag.startsWith('tag:') && all.contains(tag.substring(4))))
          tag,
    };
  }

  /// How much more a tag the user wants more of counts.
  static const moreFactor = 3;

  /// Tags by how many of [posts] have them, most first. [blocked] tags and
  /// tags of fewer than [minCount] posts are left out.
  ///
  /// The [taste] adjusts that: each post marked as not interesting takes
  /// one off its tags, [ForYouTaste.less] tags are left out, and
  /// [ForYouTaste.more] tags count [moreFactor] times (as if from
  /// [minCount] posts when no post has them, e.g. a discovered tag).
  static List<(String, int)> interests(
    Iterable<Post> posts, {
    Set<String> blocked = const {},
    ForYouTaste taste = ForYouTaste.none,
  }) {
    final unique = {for (final post in posts) keyOf(post): post}.values;
    final counts = <String, int>{};
    for (final post in unique) {
      for (final tag in tagsOf(post)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final total = unique.length;
    final result = <(String, int)>[];
    for (final MapEntry(:key, :value) in counts.entries) {
      if (taste.more.contains(key)) continue;
      final count = value - (taste.disliked[key] ?? 0);
      if (count >= minCount &&
          !blocked.contains(key) &&
          !taste.less.contains(key) &&
          !(total >= _commonSample && value > total * _commonShare)) {
        result.add((key, count));
      }
    }
    for (final tag in taste.more) {
      if (blocked.contains(tag) || taste.less.contains(tag)) continue;
      final count = max(counts[tag] ?? 0, minCount);
      result.add((tag, count * moreFactor));
    }
    return result..sort(_byCount);
  }

  static int _byCount((String, int) a, (String, int) b) {
    final byCount = b.$2.compareTo(a.$2);
    return byCount != 0 ? byCount : a.$1.compareTo(b.$1);
  }

  /// [count] different tags from the [top] interests. Tags with more posts
  /// come up more often, but only by the square root of their count, so
  /// the top few don't win every time. Tags in [avoid] (the last pick) are
  /// left out while there are enough others. Tags in [always] (the ones
  /// the user wants more of) can be picked even below the [top].
  static List<String> pick(
    List<(String, int)> interests, {
    int count = 4,
    int top = 30,
    Set<String> avoid = const {},
    Set<String> always = const {},
    Random? random,
  }) {
    final rnd = random ?? Random();
    var pool = [
      ...interests.take(top),
      ...interests.skip(top).where((it) => always.contains(it.$1)),
    ];
    final fresh = pool.where((it) => !avoid.contains(it.$1)).toList();
    if (fresh.length >= count) pool = fresh;
    final picked = <String>[];
    while (picked.length < count && pool.isNotEmpty) {
      final weights = [for (final it in pool) sqrt(it.$2.toDouble())];
      var at = rnd.nextDouble() * weights.fold(0.0, (a, b) => a + b);
      var index = 0;
      while (index < pool.length - 1 && at >= weights[index]) {
        at -= weights[index];
        index++;
      }
      picked.add(pool.removeAt(index).$1);
    }
    return picked;
  }

  /// One list from the result pages of several searches, taking turns so
  /// no tag takes over; posts already in [seen] (by view id) or in the
  /// feed are left out ([seen] holds `id-serverId` keys).
  static List<Post> mix(List<List<Post>> pages, {Set<String> seen = const {}}) {
    final taken = {...seen};
    final result = <Post>[];
    final longest = pages.fold(0, (m, it) => max(m, it.length));
    for (var i = 0; i < longest; i++) {
      for (final page in pages) {
        if (i >= page.length) continue;
        final post = page[i];
        if (taken.add(keyOf(post))) result.add(post);
      }
    }
    return result;
  }

  /// A discovered tag needs this many posts of the feed.
  static const discoverMin = 3;

  /// With at least [_commonSample] posts, tags in more than this share of
  /// the feed are too general to discover.
  static const _discoverCommonShare = 0.4;

  /// Tags that come up often in the feed's posts ([results]) but are none
  /// of the user's [known] tags: something new that goes with what they
  /// like. Artists, characters and series count double, as they say more
  /// than general tags. [exclude]d tags (blocked, not to be suggested, the
  /// ones searched for) are left out. Best first, with their score.
  static List<(String, int)> discover(
    Iterable<Post> results, {
    Set<String> known = const {},
    Set<String> exclude = const {},
  }) {
    final unique = {for (final post in results) keyOf(post): post}.values;
    final counts = <String, int>{};
    final named = <String>{};
    for (final post in unique) {
      for (final tag in tagsOf(post)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
      named.addAll(
        [
          ...post.tagsArtist,
          ...post.tagsCharacter,
          ...post.tagsCopyright,
        ].map((it) => it.trim().toLowerCase()),
      );
    }
    final total = unique.length;
    final result = [
      for (final MapEntry(:key, :value) in counts.entries)
        if (value >= discoverMin &&
            !known.contains(key) &&
            !exclude.contains(key) &&
            !(total >= _commonSample && value > total * _discoverCommonShare))
          (key, named.contains(key) ? value * 2 : value),
    ];
    return result..sort(_byCount);
  }
}
