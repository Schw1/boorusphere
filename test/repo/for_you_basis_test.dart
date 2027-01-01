import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/for_you_basis.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post(int id, [List<String> tags = const []]) =>
    Post(id: id, serverId: 'D', tags: tags);

void main() {
  final now = DateTime(2027, 1, 1);
  DateTime ago(int days) => now.subtract(Duration(days: days));

  test('a like of today counts twice as much as one a year old', () {
    expect(ForYou.recency(now, now), 2);
    expect(ForYou.recency(ago(365), now), 1);
    expect(ForYou.recency(ago(2000), now), 1);
    expect(ForYou.recency(ago(73), now), closeTo(1.8, 0.001));
    expect(ForYou.recency(null, now), 1);
    // a clock that was set back
    expect(ForYou.recency(now.add(const Duration(days: 9)), now), 2);
  });

  test('the last time the user chose a post counts', () {
    final basis = ForYouBasis(
      favorites: [(post: _post(1), at: ago(900))],
      downloads: [(post: _post(1), at: now)],
      library: [(post: _post(2), at: null)],
    );
    final weightOf = basis.weights(now);
    expect(weightOf(_post(1)), 2);
    expect(weightOf(_post(2)), 1);
    expect(ForYou.totalWeight(basis.posts, weightOf: weightOf), 3);
    expect(basis.chosenKeys, {'1-D'});
  });

  test('newer likes weigh more, older ones stay', () {
    final basis = ForYouBasis(
      favorites: [
        (post: _post(1, ['old']), at: ago(900)),
        (post: _post(2, ['new']), at: now),
      ],
    );
    expect(ForYou.interests(basis.posts, weightOf: basis.weights(now)), [
      ('new', 2.0),
      ('old', 1.0),
    ]);
  });

  test('the reasons for a post are its strongest tags', () {
    final post = _post(1, ['a', 'b', 'c', 'd']);
    expect(ForYou.reasons(post, {'b': 1, 'd': 3, 'x': 9}), ['d', 'b']);
  });
}
