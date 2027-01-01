import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';

/// A post the user likes, and since when, if that is known.
typedef LikedPost = ({Post post, DateTime? at});

/// What the "For you" feed learns from: posts the user likes, by where they
/// come from.
class ForYouBasis {
  const ForYouBasis({
    this.favorites = const [],
    this.sent = const [],
    this.library = const [],
    this.liked = const [],
    this.downloads = const [],
  });

  static const none = ForYouBasis();

  final List<LikedPost> favorites;

  /// Sent to Monbooru from the app.
  final List<LikedPost> sent;

  /// A sample of the Monbooru library.
  final List<LikedPost> library;

  /// With a thumbs up.
  final List<LikedPost> liked;

  /// Downloaded with the app.
  final List<LikedPost> downloads;

  ForYouBasis withLibrary(Iterable<Post> posts) => ForYouBasis(
    favorites: favorites,
    sent: sent,
    library: [for (final it in posts) (post: it, at: null)],
    liked: liked,
    downloads: downloads,
  );

  /// What the user did with a post in the app; the library says nothing
  /// about what the feed brought.
  List<LikedPost> get _chosen => [
    ...favorites,
    ...sent,
    ...liked,
    ...downloads,
  ];

  List<LikedPost> get _all => [..._chosen, ...library];

  List<Post> get posts => [for (final it in _all) it.post];

  /// Keys ([ForYou.keyOf]) of the posts the user chose in the app.
  Set<String> get chosenKeys => {
    for (final it in _chosen) ForYou.keyOf(it.post),
  };

  /// Posts that are in the user's Monbooru, as far as known.
  List<Post> get inMonbooru => [
    for (final it in [...sent, ...library]) it.post,
  ];

  ForYouBasis where(bool Function(Post post) test) {
    List<LikedPost> only(List<LikedPost> posts) =>
        posts.where((it) => test(it.post)).toList();
    return ForYouBasis(
      favorites: only(favorites),
      sent: only(sent),
      library: only(library),
      liked: only(liked),
      downloads: only(downloads),
    );
  }

  /// How much each post counts ([ForYou.recency]), by the last time the
  /// user chose it.
  double Function(Post post) weights(DateTime now) {
    final latest = <String, DateTime>{};
    for (final (:post, :at) in _all) {
      if (at == null) continue;
      final key = ForYou.keyOf(post);
      final known = latest[key];
      if (known == null || at.isAfter(known)) latest[key] = at;
    }
    return (post) => ForYou.recency(latest[ForYou.keyOf(post)], now);
  }
}
