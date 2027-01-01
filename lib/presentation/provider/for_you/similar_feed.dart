import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/similar_posts.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_searcher.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_state.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_basis_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// "More like this" for [post], searched on the server [serverId].
@immutable
class SimilarTo {
  const SimilarTo(this.post, this.serverId);

  final Post post;
  final String serverId;

  @override
  bool operator ==(Object other) =>
      other is SimilarTo &&
      other.post.viewId == post.viewId &&
      other.serverId == serverId;

  @override
  int get hashCode => Object.hash(post.viewId, serverId);
}

final similarFeedProvider = NotifierProvider.autoDispose
    .family<SimilarFeed, FeedState, SimilarTo>(SimilarFeed.new);

/// Posts like the one of [source]: of its artist, with its characters, and
/// with what is special about it, the most alike first.
class SimilarFeed extends Notifier<FeedState> {
  SimilarFeed(this.source);

  final SimilarTo source;

  /// nhentai turns away quick series of requests.
  static const _searchesOnNhentai = 4;

  int _lastLoad = 0;

  /// What each tag says about the likeness, as of the last refresh.
  var _weights = <String, double>{};

  @override
  FeedState build() {
    unawaited(Future.microtask(refresh));
    return const FeedState(loading: true);
  }

  FeedSearcher get _searcher => ref.read(feedSearcherProvider);

  /// Searches anew, for other ones of the post's tags.
  Future<void> refresh() async {
    if (!ref.mounted) return;
    final id = ++_lastLoad;
    bool outdated() => !ref.mounted || id != _lastLoad;
    state = const FeedState(loading: true);
    final server = _searcher.serverOf(source.serverId);
    if (server == Server.empty) {
      state = const FeedState(failed: true);
      return;
    }
    final isNhentai = NhentaiJsonParser.isNhentai(server);
    final post = source.post;
    // the newest posts tell what is usual on the booru
    final sample = isNhentai
        ? const <Post>[]
        : await _searcher.next(FeedQuery('', server));
    if (outdated()) return;
    final usual = SimilarPosts.usual(sample);
    final basis = await ref.read(forYouBasisProvider.notifier).known();
    if (outdated()) return;
    final known = KnownNames.of(basis.posts);
    final taste = ref.read(forYouFeedbackStoreProvider).taste();
    final searches = SimilarPosts.searches(
      post,
      usual: usual,
      known: known,
      exclude: {..._searcher.blockedOn(server), ...taste.never},
      pairs: FeedSearcher.takesPairs(server),
      count: isNhentai ? _searchesOnNhentai : SimilarPosts.maxSearches,
    );
    _weights = SimilarPosts.weights(
      post,
      usual: usual,
      sampled: sample.length,
      known: known,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    state = FeedState(
      loading: true,
      queries: [
        for (final (i, tags) in searches.indexed)
          FeedQuery(
            tags.first,
            server,
            companion: tags.length > 1 ? tags[1] : null,
            // old ones too: they are as much alike as new ones
            random: true,
            seed: 1 + (now + i) % 0x7ffffffe,
          ),
      ],
    );
    await _addPage(outdated);
  }

  Future<void> loadMore() async {
    if (state.loading || state.posts.isEmpty) return;
    final id = ++_lastLoad;
    state = state.copyWith(loading: true);
    await _addPage(() => !ref.mounted || id != _lastLoad);
  }

  Future<void> _addPage(bool Function() outdated) async {
    final pages = await _searcher.nextOfAll(
      state.queries.where((it) => !it.done).toList(),
      outdated: outdated,
    );
    if (outdated()) return;
    final feedback = ref.read(forYouFeedbackStoreProvider);
    final taste = feedback.taste();
    final hidden = feedback.hiddenKeys;
    final posts = [
      ...state.posts,
      ...ForYou.rank(
        [
          for (final (_, page) in pages)
            [
              for (final post in page)
                if (!hidden.contains(post.viewId) &&
                    !post.hasAnyTag(taste.never) &&
                    !_isSource(post))
                  post,
            ],
        ],
        weights: _weights,
        less: taste.less,
        seen: {for (final it in state.posts) it.viewId},
        scoreTags: SimilarPosts.scoreTags,
      ),
    ];
    state = state.copyWith(posts: posts, loading: false, failed: posts.isEmpty);
  }

  /// The post itself (also on another booru), or another version of it:
  /// those are in its details.
  bool _isSource(Post post) {
    final own = source.post;
    return post.viewId == own.viewId ||
        (own.fileMd5.isNotEmpty && post.fileMd5 == own.fileMd5) ||
        PostVariants.collapse([own, post]).length == 1;
  }
}
