import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';

/// What a feed made of several searches shows.
class FeedState {
  const FeedState({
    this.posts = const [],
    this.queries = const [],
    this.loading = false,
    this.failed = false,
    this.noInterests = false,
    this.hasPrevious = false,
    this.anchor = '',
    this.rating = '',
    this.session = 0,
  });

  final List<Post> posts;
  final List<FeedQuery> queries;
  final bool loading;

  /// Nothing was found.
  final bool failed;

  /// "For you": there is nothing yet to learn from.
  final bool noInterests;

  /// "For you": the feed before this one can be brought back.
  final bool hasPrevious;

  /// `Post.viewId` of the post the user was at, '' at the top.
  final String anchor;

  /// The rating chosen in the settings when the feed was loaded: with
  /// another one it isn't shown anymore.
  final String rating;

  /// Changes when [posts] is another list, not just a longer one.
  final int session;

  FeedState copyWith({
    List<Post>? posts,
    List<FeedQuery>? queries,
    bool? loading,
    bool? failed,
    bool? noInterests,
    bool? hasPrevious,
    String? anchor,
    String? rating,
    int? session,
  }) => FeedState(
    posts: posts ?? this.posts,
    queries: queries ?? this.queries,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
    noInterests: noInterests ?? this.noInterests,
    hasPrevious: hasPrevious ?? this.hasPrevious,
    anchor: anchor ?? this.anchor,
    rating: rating ?? this.rating,
    session: session ?? this.session,
  );
}
