import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/utils/extensions/string.dart';

/// Versions of a picture among the loaded posts (with and without text,
/// another outfit …), shown as one: the first of them, [post], stands for
/// the [others].
class PostVariants {
  const PostVariants(this.post, this.others);

  final Post post;
  final List<Post> others;

  List<Post> get all => [post, ...others];

  /// Most parents followed up from a post, in case a booru has a circle.
  static const _maxDepth = 10;

  /// [posts] with the versions of a picture put together, in the order of
  /// the first of each. Boorus link them as parent and children; posts
  /// belong together if they lead to the same parent.
  static List<PostVariants> collapse(Iterable<Post> posts) {
    final parents = {
      for (final post in posts)
        if (post.parentId > 0) (post.serverId, post.id): post.parentId,
    };
    final groups = <(String, int), PostVariants>{};
    for (final post in posts) {
      var root = post.id;
      for (var i = 0; i < _maxDepth; i++) {
        final parent = parents[(post.serverId, root)];
        if (parent == null) break;
        root = parent;
      }
      final key = (post.serverId, root);
      final group = groups[key];
      if (group == null) {
        groups[key] = PostVariants(post, []);
      } else {
        group.others.add(post);
      }
    }
    return groups.values.toList();
  }

  /// The post all versions of the picture hang on.
  int get rootId => post.parentId > 0 ? post.parentId : post.id;

  static final _ofOnePicture = RegExp(r'^-?(parent|id|pool|ordpool):');

  /// Whether [query] asks for the posts of one picture or pool, where each
  /// version is wanted.
  static bool isWantedBy(String query) =>
      query.toWordList().any(_ofOnePicture.hasMatch);
}
