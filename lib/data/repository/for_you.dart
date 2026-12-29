import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';

/// What the user told the feed: tags they want more of ([more]), less of
/// ([less]) or never ([never]), and the tags of the [dislikedPosts] posts
/// they marked as not interesting ([disliked], by how many of those posts
/// have each).
class ForYouTaste {
  const ForYouTaste({
    this.more = const {},
    this.less = const {},
    this.never = const {},
    this.disliked = const {},
    this.dislikedPosts = 0,
  });

  final Set<String> more;
  final Set<String> less;
  final Set<String> never;
  final Map<String, int> disliked;
  final int dislikedPosts;

  static const none = ForYouTaste();
}

/// The "For you" feed: which tags interest the user, judged by the posts
/// they like (favorites, sent to Monbooru, in their Monbooru library, a
/// thumbs up), and how the searches for them are mixed into one feed.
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

  /// A tag counts from this many posts on.
  static const minCount = 1;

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

  /// A tag the user wants more of counts at least as much as their
  /// [_moreReference]th most common tag.
  static const _moreReference = 5;

  /// How much a tag the user wants less of still counts.
  static const lessFactor = 0.25;

  /// How often each tag is in [posts] (each post once), and how many
  /// posts that is.
  static ({Map<String, int> counts, int total}) _count(Iterable<Post> posts) {
    final unique = {for (final post in posts) keyOf(post): post}.values;
    final counts = <String, int>{};
    for (final post in unique) {
      for (final tag in tagsOf(post)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    return (counts: counts, total: unique.length);
  }

  /// How much each liked post the feed found with a tag adds to its weight,
  /// and how many count at most.
  static const _hitBoost = 0.2;
  static const _maxHits = 5;

  /// A tag is searched together with one that is with it in this many liked
  /// posts.
  static const pairMin = 3;

  /// The tag that goes best with [tag] in [posts]: often with it, and not
  /// so much without it. Only tags of [weights] that aren't [less]; null if
  /// none is in [pairMin] posts with it.
  static String? companionOf(
    String tag,
    Iterable<Post> posts, {
    required Map<String, double> weights,
    Set<String> less = const {},
  }) {
    final together = _count(
      posts.where((it) => tagsOf(it).contains(tag)),
    ).counts;
    final counts = _count(posts).counts;
    final result = [
      for (final MapEntry(:key, :value) in together.entries)
        if (key != tag &&
            value >= pairMin &&
            weights.containsKey(key) &&
            !less.contains(key))
          (key, value * value / counts[key]!),
    ]..sort(_byWeight);
    return result.isEmpty ? null : result.first.$1;
  }

  /// Tags with their weight, most first: how many of [posts] have them.
  /// [blocked] tags are left out.
  ///
  /// The [taste] adjusts that. Posts marked as not interesting count
  /// against their tags in proportion: a tag in `n` liked and `d` such
  /// posts weighs `n × n / (n + d)`, so it gets rarer the more often it
  /// comes with posts the user doesn't want, but a thumbs down or two
  /// don't throw out a tag of just a few liked posts (only "never" does).
  /// [ForYouTaste.never] tags are left out, [ForYouTaste.less] tags count
  /// [lessFactor] as much, and [ForYouTaste.more] tags [moreFactor] times
  /// as much, but at least as much as the user's [_moreReference]th most
  /// common tag (also when no post has them, e.g. a discovered tag).
  static List<(String, double)> interests(
    Iterable<Post> posts, {
    Set<String> blocked = const {},
    ForYouTaste taste = ForYouTaste.none,
    Map<String, int> hits = const {},
  }) {
    final (:counts, :total) = _count(posts);
    bool skipped(String tag) =>
        blocked.contains(tag) ||
        taste.never.contains(tag) ||
        taste.more.contains(tag);
    final result = <(String, double)>[];
    for (final MapEntry(:key, :value) in counts.entries) {
      if (value < minCount ||
          skipped(key) ||
          (total >= _commonSample && value > total * _commonShare)) {
        continue;
      }
      final weight =
          value *
          value /
          (value + (taste.disliked[key] ?? 0)) *
          (1 + _hitBoost * min(hits[key] ?? 0, _maxHits));
      final less = taste.less.contains(key);
      result.add((key, less ? weight * lessFactor : weight));
    }
    result.sort(_byWeight);
    final reference = result.length >= _moreReference
        ? result[_moreReference - 1].$2
        : 0.0;
    for (final tag in taste.more) {
      if (blocked.contains(tag) || taste.never.contains(tag)) continue;
      final count = max(counts[tag] ?? 0, minCount);
      result.add((tag, max(count * moreFactor, reference).toDouble()));
    }
    return result..sort(_byWeight);
  }

  /// A tag in this many posts marked as not interesting can be why.
  static const suspectMin = 3;

  /// How many times as often a suspect is in posts marked as not
  /// interesting as in posts the user likes, at least.
  static const _suspectRatio = 4;

  /// Tags that are probably why the user marked posts as not interesting:
  /// in at least [suspectMin] of them, but hardly in what they like
  /// ([posts]: in at most a [_suspectRatio]th as many), most first. Tags in
  /// most of those posts (with enough of them) are too general to be the
  /// reason, and tags the user already chose more, less or never for or
  /// [blocked] aren't suspects. The feed doesn't discover them, and offers
  /// them for less or never.
  static List<(String, int)> suspects(
    Iterable<Post> posts, {
    ForYouTaste taste = ForYouTaste.none,
    Set<String> blocked = const {},
  }) {
    final counts = _count(posts).counts;
    final total = taste.dislikedPosts;
    final result = [
      for (final MapEntry(:key, :value) in taste.disliked.entries)
        if (value >= suspectMin &&
            (counts[key] ?? 0) * _suspectRatio <= value &&
            !(total >= _commonSample && value > total * _commonShare) &&
            !ignored.contains(key) &&
            !blocked.contains(key) &&
            !taste.more.contains(key) &&
            !taste.less.contains(key) &&
            !taste.never.contains(key))
          (key, value),
    ];
    return result..sort(_byWeight);
  }

  static int _byWeight((String, num) a, (String, num) b) {
    final byWeight = b.$2.compareTo(a.$2);
    return byWeight != 0 ? byWeight : a.$1.compareTo(b.$1);
  }

  /// [count] different tags of [interests] (or only of the [top] ones),
  /// each drawn by chance in proportion to its weight: common tags come up
  /// more often, but every tag can. Tags in [avoid] (the last pick) are
  /// left out while there are enough others.
  static List<String> pick(
    List<(String, num)> interests, {
    int count = 4,
    int? top,
    Set<String> avoid = const {},
    Random? random,
  }) {
    final rnd = random ?? Random();
    var pool = [...top == null ? interests : interests.take(top)];
    final fresh = pool.where((it) => !avoid.contains(it.$1)).toList();
    if (fresh.length >= count) pool = fresh;
    final picked = <String>[];
    while (picked.length < count && pool.isNotEmpty) {
      final weights = [for (final it in pool) it.$2.toDouble()];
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

  /// How many of a post's tags count for its [score], the strongest ones.
  static const _scoreTags = 6;

  /// How much of its score a post with a tag the user wants less of keeps.
  static const _lessPostFactor = 0.5;

  /// How well [post] as a whole fits the user: the roots of the weights
  /// ([weights]: [interests] as a map) of its strongest tags, so several
  /// matching tags beat a single strong one. A [less] tag adds nothing and
  /// lowers the score.
  static double score(
    Post post, {
    Map<String, double> weights = const {},
    Set<String> less = const {},
  }) {
    final tags = tagsOf(post);
    final matches = [
      for (final tag in tags)
        if (!less.contains(tag)) sqrt(weights[tag] ?? 0),
    ]..sort((a, b) => b.compareTo(a));
    final sum = matches.take(_scoreTags).fold(0.0, (a, b) => a + b);
    return tags.any(less.contains) ? sum * _lessPostFactor : sum;
  }

  /// How much each post already taken from a search lowers the rank of the
  /// next one from it, so no tag takes over.
  static const _samePagePenalty = 0.3;

  /// One list from the result pages of several searches, the best fitting
  /// posts ([score]) first, without one search taking over. Without
  /// [weights] the searches simply take turns. Posts already in [seen]
  /// (`id-serverId` keys) or in the feed are left out.
  static List<Post> rank(
    List<List<Post>> pages, {
    Map<String, double> weights = const {},
    Set<String> less = const {},
    Set<String> seen = const {},
  }) {
    final taken = {...seen};
    final queues = [
      for (final page in pages)
        [
          for (final (i, post) in page.indexed)
            (
              post: post,
              at: i,
              score: score(post, weights: weights, less: less),
            ),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.at.compareTo(b.at);
        }),
    ];
    final used = List.filled(queues.length, 0);
    final next = List.filled(queues.length, 0);
    final result = <Post>[];
    while (true) {
      var best = -1;
      var bestValue = 0.0;
      for (var i = 0; i < queues.length; i++) {
        // skip what another search already brought
        while (next[i] < queues[i].length &&
            taken.contains(keyOf(queues[i][next[i]].post))) {
          next[i]++;
        }
        if (next[i] >= queues[i].length) continue;
        final value =
            (1 + queues[i][next[i]].score) / (1 + _samePagePenalty * used[i]);
        if (best < 0 ||
            value > bestValue ||
            (value == bestValue && used[i] < used[best])) {
          best = i;
          bestValue = value;
        }
      }
      if (best < 0) return result;
      final post = queues[best][next[best]++].post;
      used[best]++;
      taken.add(keyOf(post));
      result.add(post);
    }
  }

  /// The share of the feed kept for posts of discovered tags, unless the
  /// user chose another one.
  static const discoveryShare = 0.2;

  /// [familiar] posts with [fresh] ones (of discovered tags) spread among
  /// them: at least [share] of the feed while there are any, so
  /// ranking by taste doesn't push the new things to the end. With more of
  /// them they are spread evenly.
  static List<Post> interleave(
    List<Post> familiar,
    List<Post> fresh, {
    double share = discoveryShare,
  }) {
    final total = familiar.length + fresh.length;
    if (total == 0) return const [];
    final part = max(share, fresh.length / total);
    final result = <Post>[];
    var f = 0;
    var n = 0;
    while (result.length < total) {
      final due = n < ((result.length + 1) * part + 1e-9).floor();
      if (n < fresh.length && (due || f >= familiar.length)) {
        result.add(fresh[n++]);
      } else {
        result.add(familiar[f++]);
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
    return result..sort(_byWeight);
  }
}
