import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/similar_posts.dart';
import 'package:flutter_test/flutter_test.dart';

const _post = Post(
  id: 1,
  serverId: 'D',
  tags: ['someone', 'miku', 'vocaloid', '1girl', 'maid', 'lantern', 'rain'],
  tagsArtist: ['someone'],
  tagsCharacter: ['miku'],
  tagsCopyright: ['vocaloid'],
);

void main() {
  /// Every other post is a 1girl, one in twenty a maid.
  final usual = SimilarPosts.usual([
    for (var i = 0; i < 100; i++)
      Post(
        id: 100 + i,
        serverId: 'D',
        tags: [if (i.isEven) '1girl', if (i % 20 == 0) 'maid'],
      ),
  ]);

  List<List<String>> searches(
    Post post, {
    bool pairs = true,
    Set<String> exclude = const {},
    KnownNames known = const KnownNames(),
  }) => SimilarPosts.searches(
    post,
    usual: usual,
    pairs: pairs,
    exclude: exclude,
    known: known,
    random: Random(1),
  );

  test('usual: the share of posts with a tag', () {
    expect(usual, {'1girl': 0.5, 'maid': 0.05});
    expect(SimilarPosts.usual(const []), isEmpty);
  });

  test('artist, character and special motifs are searched for', () {
    final result = searches(_post);
    expect(result, contains(equals(['someone'])));
    expect(result, contains(equals(['miku'])));
    expect(
      result.where((it) => it.length == 2 && it.first == 'miku'),
      hasLength(1),
    );
    expect(result, contains(equals(['maid'])));
    expect(result.length, lessThanOrEqualTo(SimilarPosts.maxSearches));
    // in every other post: says nothing
    expect(result.expand((it) => it), isNot(contains('1girl')));
  });

  test('only single tags where the booru takes no pairs', () {
    expect(searches(_post, pairs: false).every((it) => it.length == 1), isTrue);
  });

  test('tags the user never wants are not searched for', () {
    final tags = searches(_post, exclude: {'maid', 'miku'}).expand((it) => it);
    expect(tags, isNot(contains('maid')));
    expect(tags, isNot(contains('miku')));
  });

  test('names known from other boorus count on one without categories', () {
    const plain = Post(
      id: 2,
      serverId: 'R',
      tags: ['someone', 'miku', 'lantern'],
    );
    final result = searches(
      plain,
      known: const KnownNames(artists: {'someone'}, characters: {'miku'}),
    );
    expect(result.take(2), [
      ['someone'],
      ['miku'],
    ]);
  });

  test('a post with only common tags finds nothing to search for', () {
    expect(
      searches(const Post(id: 3, serverId: 'D', tags: ['1girl'])),
      isEmpty,
    );
  });

  test('rare tags and names say more about the likeness', () {
    final weights = SimilarPosts.weights(_post, usual: usual, sampled: 100);
    expect(weights['lantern'], greaterThan(weights['maid']!));
    expect(weights['maid'], greaterThan(weights['1girl']!));
    expect(weights['miku'], closeTo(weights['lantern']! * 2, 0.001));
    expect(weights.values.every((it) => it > 0), isTrue);
  });
}
