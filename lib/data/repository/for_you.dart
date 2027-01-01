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

  /// How long it takes until a like counts as an old one.
  static const _recentDays = 365;

  /// How much a like counts that is from [at]: twice as much today as one
  /// that is a year old or more. Those of unknown age count as old, so the
  /// user's taste of today shows without the older one going away.
  static double recency(DateTime? at, DateTime now) {
    if (at == null) return 1;
    final days = now.difference(at).inHours / 24;
    return 2 - (days / _recentDays).clamp(0, 1);
  }

  /// How much [posts] count together (each post once, by [weightOf]).
  static double totalWeight(
    Iterable<Post> posts, {
    double Function(Post post)? weightOf,
  }) => {
    for (final post in posts) keyOf(post): weightOf?.call(post) ?? 1.0,
  }.values.fold(0, (a, b) => a + b);

  /// How much each liked post the feed found with a tag adds to its weight,
  /// and how many count at most.
  static const _hitBoost = 0.2;
  static const _maxHits = 5;

  /// How much more an artist, character or series counts than a general
  /// tag: it says more about what the user likes.
  static const namedFactor = 2;

  static Iterable<String> _tidy(Iterable<String> tags) =>
      tags.map((it) => it.trim().toLowerCase());

  /// The artists, characters and series among the tags of [posts].
  static Set<String> _namedIn(Iterable<Post> posts) => {
    for (final post in posts) ...[
      ..._tidy(post.tagsArtist),
      ..._tidy(post.tagsCharacter),
      ..._tidy(post.tagsCopyright),
    ],
  };

  /// With this many liked posts a tag is one the user knows, or with at
  /// least [_knownShare] of them.
  static const _knownMin = 3;
  static const _knownShare = 0.05;

  /// Tags the user already knows, judged by the [posts] they like: the feed
  /// doesn't offer them as something new. In a big library nearly every tag
  /// is in some post, so one or two of many don't count.
  static Set<String> knownTags(Iterable<Post> posts) {
    final (:counts, :total) = _count(posts);
    return {
      for (final MapEntry(:key, :value) in counts.entries)
        if (value >= _knownMin || value >= total * _knownShare) key,
    };
  }

  /// Two tags are searched together if they are in this many liked posts
  /// together.
  static const pairMin = 3;

  /// A tag that is in this share of another one's posts goes without saying
  /// there (`animal_ears` with `cat_ears`): both find what one does.
  static const _impliedShare = 0.9;

  /// For up to [count] of [tags] the tag to search it together with, judged
  /// by the [posts] the user likes: a character or series with a motif (a
  /// general tag), or else two motifs. Only tags of [weights] that aren't
  /// [less], none that goes without saying, and each in one pair only.
  static Map<String, String> pairs(
    Iterable<String> tags,
    Iterable<Post> posts, {
    required Map<String, double> weights,
    Set<String> less = const {},
    int count = 2,
  }) {
    final unique = {for (final post in posts) keyOf(post): post}.values;
    final tagSets = [for (final post in unique) tagsOf(post)];
    final counts = <String, int>{};
    for (final tag in tagSets.expand((it) => it)) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
    final artists = {for (final post in unique) ..._tidy(post.tagsArtist)};
    final subjects = {
      for (final post in unique) ...[
        ..._tidy(post.tagsCharacter),
        ..._tidy(post.tagsCopyright),
      ],
    };

    final result = <String, String>{};
    final used = <String>{};
    final together = <String, Map<String, int>>{};
    Map<String, int> togetherWith(String tag) => together.putIfAbsent(tag, () {
      final found = <String, int>{};
      for (final set in tagSets) {
        if (!set.contains(tag)) continue;
        for (final other in set) {
          found[other] = (found[other] ?? 0) + 1;
        }
      }
      return found;
    });

    /// The best partner: often with [tag], and not so much without it.
    String? partnerOf(String tag, {required bool withSubject}) {
      final found = <(String, double)>[];
      for (final MapEntry(key: other, value: both) in togetherWith(
        tag,
      ).entries) {
        if (other == tag ||
            both < pairMin ||
            used.contains(other) ||
            artists.contains(other) ||
            less.contains(other) ||
            !weights.containsKey(other)) {
          continue;
        }
        final tagIsSubject = subjects.contains(tag);
        final otherIsSubject = subjects.contains(other);
        if (tagIsSubject && otherIsSubject) continue;
        if ((tagIsSubject || otherIsSubject) != withSubject) continue;
        // the motif may go without saying with the character, or one motif
        // with the other
        final limit = tagIsSubject
            ? counts[tag]!
            : otherIsSubject
            ? counts[other]!
            : min(counts[tag]!, counts[other]!);
        if (both >= limit * _impliedShare) continue;
        found.add((other, both * both / counts[other]!));
      }
      if (found.isEmpty) return null;
      return (found..sort(_byWeight)).first.$1;
    }

    for (final withSubject in [true, false]) {
      for (final tag in tags) {
        if (result.length >= count) return result;
        if (used.contains(tag) || artists.contains(tag)) continue;
        final partner = partnerOf(tag, withSubject: withSubject);
        if (partner == null) continue;
        result[tag] = partner;
        used.addAll([tag, partner]);
      }
    }
    return result;
  }

  /// Tags with their weight, most first: how many of [posts] have them,
  /// each post counting as much as [weightOf] says (see [recency]).
  /// [blocked] tags are left out, artists, characters and series count
  /// [namedFactor] times as much, and tags that found posts the user liked
  /// ([hits]) up to twice as much.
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
    double Function(Post post)? weightOf,
  }) {
    final (:counts, :total) = _count(posts);
    final weighted = <String, double>{};
    for (final post in {for (final it in posts) keyOf(it): it}.values) {
      final weight = weightOf?.call(post) ?? 1;
      for (final tag in tagsOf(post)) {
        weighted[tag] = (weighted[tag] ?? 0) + weight;
      }
    }
    bool skipped(String tag) =>
        blocked.contains(tag) ||
        taste.never.contains(tag) ||
        taste.more.contains(tag);
    final named = _namedIn(posts);
    final result = <(String, double)>[];
    for (final MapEntry(:key, :value) in counts.entries) {
      if (value < minCount ||
          skipped(key) ||
          (total >= _commonSample && value > total * _commonShare)) {
        continue;
      }
      final likes = weighted[key]!;
      final weight =
          likes *
          likes /
          (likes + (taste.disliked[key] ?? 0)) *
          (1 + _hitBoost * min(hits[key] ?? 0, _maxHits)) *
          (named.contains(key) ? namedFactor : 1);
      final less = taste.less.contains(key);
      result.add((key, less ? weight * lessFactor : weight));
    }
    result.sort(_byWeight);
    final reference = result.length >= _moreReference
        ? result[_moreReference - 1].$2
        : 0.0;
    for (final tag in taste.more) {
      if (blocked.contains(tag) || taste.never.contains(tag)) continue;
      final likes = max(weighted[tag] ?? 0, minCount.toDouble());
      result.add((tag, max(likes * moreFactor, reference)));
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

  /// How much each tag of [interests] (from liked posts that count [total]
  /// together, see [totalWeight]) says about
  /// the user's taste, to rank posts by ([score]): how much more often it is
  /// in what they like than in what the searches found anyway ([pages], each
  /// with the tags it was searched with). So a favorite artist counts a lot
  /// and `long_hair`, common everywhere, next to nothing.
  static Map<String, double> affinity(
    List<(String, double)> interests, {
    required double total,
    required Iterable<(List<String>, List<Post>)> pages,
  }) {
    final all = <String, int>{};
    var posts = 0;
    // a search's own tags are in all of its posts, which says nothing
    final own = <String, ({int posts, int having})>{};
    for (final (searched, page) in pages) {
      posts += page.length;
      final counts = <String, int>{};
      for (final tag in page.expand(tagsOf)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
      for (final MapEntry(:key, :value) in counts.entries) {
        all[key] = (all[key] ?? 0) + value;
      }
      for (final tag in searched) {
        final before = own[tag] ?? (posts: 0, having: 0);
        own[tag] = (
          posts: before.posts + page.length,
          having: before.having + (counts[tag] ?? 0),
        );
      }
    }
    final result = <String, double>{};
    for (final (tag, weight) in interests) {
      final mine = own[tag] ?? (posts: 0, having: 0);
      final having = (all[tag] ?? 0) - mine.having;
      // smoothed: with few posts, a tag that isn't there isn't rare yet
      final usual = (having + 0.5) / (posts - mine.posts + 50);
      final lift = weight / max(total, 1.0) / usual;
      if (lift <= 1) continue;
      // one or two posts are little to go by
      result[tag] = (log(1 + lift) / ln2 - 1) * weight / (weight + 2);
    }
    return result;
  }

  /// How many of a post's tags count for its [score], the strongest ones.
  static const _scoreTags = 6;

  /// The tags of [post] that say most about why it fits the user, by their
  /// [weights] ([affinity]), at most as many as count for its [score].
  static List<String> reasons(Post post, Map<String, double> weights) {
    final tags = [
      for (final tag in tagsOf(post))
        if (weights[tag] case final weight?) (tag, weight),
    ]..sort(_byWeight);
    return [for (final (tag, _) in tags.take(_scoreTags)) tag];
  }

  /// How much of its score a post with a tag the user wants less of keeps.
  static const _lessPostFactor = 0.5;

  /// How well [post] as a whole fits the user: the sum of the [weights]
  /// ([affinity]) of its strongest tags. A [less] tag adds nothing and
  /// lowers the score.
  static double score(
    Post post, {
    Map<String, double> weights = const {},
    Set<String> less = const {},
    int scoreTags = _scoreTags,
  }) {
    final tags = tagsOf(post);
    final matches = [
      for (final tag in tags)
        if (!less.contains(tag)) weights[tag] ?? 0.0,
    ]..sort((a, b) => b.compareTo(a));
    final sum = matches.take(scoreTags).fold(0.0, (a, b) => a + b);
    return tags.any(less.contains) ? sum * _lessPostFactor : sum;
  }

  /// How much each post already taken from a search lowers the rank of the
  /// next one from it, so no tag takes over.
  static const _samePagePenalty = 0.3;

  /// One list from the result pages of several searches, the best fitting
  /// posts ([score]) first, without one search taking over. Without
  /// [weights] the searches simply take turns. At most [scoreTags] tags of
  /// a post count. Posts already in [seen]
  /// (`id-serverId` keys) or in the feed are left out.
  static List<Post> rank(
    List<List<Post>> pages, {
    Map<String, double> weights = const {},
    Set<String> less = const {},
    Set<String> seen = const {},
    int scoreTags = _scoreTags,
  }) {
    final taken = {...seen};
    final queues = [
      for (final page in pages)
        [
          for (final (i, post) in page.indexed)
            (
              post: post,
              at: i,
              score: score(
                post,
                weights: weights,
                less: less,
                scoreTags: scoreTags,
              ),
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
  /// them, so ranking by taste doesn't push the new things to the end:
  /// [share] of the feed, as long as there are enough of both. The fresh
  /// ones too many for that are the `rest`.
  static ({List<Post> posts, List<Post> rest}) interleave(
    List<Post> familiar,
    List<Post> fresh, {
    double share = discoveryShare,
  }) {
    final result = <Post>[];
    var f = 0;
    var n = 0;
    while (true) {
      final due = n < ((result.length + 1) * share + 1e-9).floor();
      if (due && n < fresh.length) {
        result.add(fresh[n++]);
      } else if (f < familiar.length) {
        result.add(familiar[f++]);
      } else {
        return (posts: result, rest: fresh.sublist(n));
      }
    }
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
    final named = _namedIn(unique);
    for (final tag in unique.expand(tagsOf)) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
    final total = unique.length;
    final result = [
      for (final MapEntry(:key, :value) in counts.entries)
        if (value >= discoverMin &&
            !known.contains(key) &&
            !exclude.contains(key) &&
            !(total >= _commonSample && value > total * _discoverCommonShare))
          (key, named.contains(key) ? value * namedFactor : value),
    ];
    return result..sort(_byWeight);
  }
}
