import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';

/// Artists, characters and series the app knows by name. Many boorus don't
/// tell them apart from other tags, but the names are mostly the same on
/// all of them.
class KnownNames {
  const KnownNames({
    this.artists = const {},
    this.characters = const {},
    this.series = const {},
  });

  factory KnownNames.of(Iterable<Post> posts) {
    Set<String> tidy(Iterable<String> Function(Post post) tagsOf) => {
      for (final post in posts)
        for (final tag in tagsOf(post)) tag.trim().toLowerCase(),
    };
    return KnownNames(
      artists: tidy((it) => it.tagsArtist),
      characters: tidy((it) => it.tagsCharacter),
      series: tidy((it) => it.tagsCopyright),
    );
  }

  final Set<String> artists;
  final Set<String> characters;
  final Set<String> series;
}

/// "More like this": which searches find posts similar to one, and how much
/// each of its tags says about the likeness.
class SimilarPosts {
  SimilarPosts._();

  /// Searches at most.
  static const maxSearches = 8;

  /// A tag in more than this share of a booru's posts (1girl, solo …)
  /// doesn't make posts alike: it isn't searched for.
  static const _commonShare = 0.15;

  /// How many of a post's tags count for how alike it is.
  static const scoreTags = 12;

  static const _names = 2;
  static const _motifs = 4;

  /// How often each tag is in [posts], as a share of them: a sample of what
  /// is usual on the booru.
  static Map<String, double> usual(Iterable<Post> posts) {
    final counts = <String, int>{};
    for (final tag in posts.expand(ForYou.tagsOf)) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
    return {
      for (final MapEntry(:key, :value) in counts.entries)
        key: value / posts.length,
    };
  }

  /// Tags to search for posts like [post], each on its own or two together
  /// (with [pairs]): its artists and characters, its series, and the motifs
  /// that are special about it, judged by what is [usual] on the booru.
  /// [exclude]d tags aren't searched for. The motifs are drawn by chance, so
  /// another go finds other posts.
  static List<List<String>> searches(
    Post post, {
    Map<String, double> usual = const {},
    KnownNames known = const KnownNames(),
    Set<String> exclude = const {},
    bool pairs = true,
    int count = maxSearches,
    Random? random,
  }) {
    final own = KnownNames.of([post]);
    final tags = ForYou.tagsOf(post).difference(exclude);
    Set<String> named(Set<String> mine, Set<String> others) =>
        tags.intersection({...mine, ...others});
    final artists = named(own.artists, known.artists);
    final characters = named(
      own.characters,
      known.characters,
    ).difference(artists);
    final series = named(
      own.series,
      known.series,
    ).difference(artists).difference(characters);

    final rest = [
      for (final tag in tags)
        if (!artists.contains(tag) &&
            !characters.contains(tag) &&
            !series.contains(tag) &&
            (usual[tag] ?? 0) <= _commonShare)
          tag,
    ]..shuffle(random ?? Random());
    // Tags the sample has are sure to find more; the others are the more
    // special ones, but may be one of a kind: half of each.
    final motifs = {
      ...rest.where(usual.containsKey).take(_motifs ~/ 2),
      ...rest.where((it) => !usual.containsKey(it)).take(_motifs ~/ 2),
      ...rest,
    }.take(_motifs).toList();

    final subjects = characters.isEmpty ? series : characters;
    final result = [
      for (final tag in artists.take(_names)) [tag],
      for (final tag in characters.take(_names)) [tag],
      if (pairs) ...[
        for (final (i, tag) in subjects.take(_names).indexed)
          if (i < motifs.length) [tag, motifs[i]],
        if (motifs.length >= 2) [motifs.first, motifs.last],
      ] else if (characters.isEmpty)
        for (final tag in series.take(1)) [tag],
      for (final tag in motifs) [tag],
    ];
    // nothing special about it: at least its series
    if (result.isEmpty && series.isNotEmpty) result.add([series.first]);
    return result.take(count).toList();
  }

  /// How much each tag of [post] says about the likeness of a post that has
  /// it too: the rarer on the booru ([usual], a sample of [sampled] posts),
  /// the more; artists, characters and series count double.
  static Map<String, double> weights(
    Post post, {
    required Map<String, double> usual,
    required int sampled,
    KnownNames known = const KnownNames(),
  }) {
    final own = KnownNames.of([post]);
    final named = {
      ...own.artists,
      ...own.characters,
      ...own.series,
      ...known.artists,
      ...known.characters,
      ...known.series,
    };
    return {
      for (final tag in ForYou.tagsOf(post))
        tag:
            log((sampled + 1) / ((usual[tag] ?? 0) * sampled + 0.5)) *
            (named.contains(tag) ? ForYou.namedFactor : 1),
    };
  }
}
