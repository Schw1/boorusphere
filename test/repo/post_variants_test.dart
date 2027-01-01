import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post(int id, {int parent = 0, String server = 'D'}) =>
    Post(id: id, serverId: server, parentId: parent);

List<List<int>> _ids(List<Post> posts) => [
  for (final it in PostVariants.collapse(posts))
    [for (final post in it.all) post.id],
];

void main() {
  test('parent and children are one, in the place of the first', () {
    expect(
      _ids([
        _post(9),
        _post(5, parent: 3),
        _post(8),
        _post(3),
        _post(4, parent: 3),
      ]),
      [
        [9],
        [5, 3, 4],
        [8],
      ],
    );
  });

  test('children belong together without their parent', () {
    final groups = PostVariants.collapse([
      _post(5, parent: 3),
      _post(4, parent: 3),
    ]);
    expect(groups.single.others.single.id, 4);
    expect(groups.single.rootId, 3);
  });

  test('a child of a child belongs to the same picture', () {
    expect(_ids([_post(1), _post(2, parent: 1), _post(3, parent: 2)]), [
      [1, 2, 3],
    ]);
  });

  test('the same numbers on two boorus are different pictures', () {
    expect(_ids([_post(1), _post(2, parent: 1, server: 'E')]), [
      [1],
      [2],
    ]);
  });

  test('a circle of parents does not hang', () {
    expect(
      _ids([_post(1, parent: 2), _post(2, parent: 1)]).expand((it) => it),
      unorderedEquals([1, 2]),
    );
  });

  test('a search for the versions of a picture shows all of them', () {
    expect(PostVariants.isWantedBy('parent:5'), isTrue);
    expect(PostVariants.isWantedBy('cat ordpool:7'), isTrue);
    expect(PostVariants.isWantedBy('cat_ears parent'), isFalse);
  });
}
