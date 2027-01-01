import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/for_you/similar_feed.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_query_chips.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_server_menu.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_timeline.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// "More like this": posts similar to [post], on its server or another one.
@RoutePage()
class SimilarPage extends HookConsumerWidget {
  const SimilarPage({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serverStateProvider);
    final serverId = useState(post.serverId);
    final provider = similarFeedProvider(SimilarTo(post, serverId.value));
    final state = ref.watch(provider);
    final feed = ref.read(provider.notifier);
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final hidden = feedback.hiddenKeys;
    final never = feedback.tagsWith(ForYouTagChoice.never).toSet();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.similar.title),
        actions: [
          FeedServerMenu(
            servers: servers,
            selected: serverId.value,
            onSelected: (id) => serverId.value = id,
          ),
          IconButton(
            tooltip: context.t.forYou.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: state.loading ? null : feed.refresh,
          ),
        ],
      ),
      body: Column(
        children: [
          FeedQueryChips(
            queries: state.queries,
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: ExtendedImage.network(
                post.previewFile,
                headers: ref.watch(postHeadersFactoryProvider(post)),
                width: 40,
                height: 40,
                fit: BoxFit.cover,
              ),
            ),
          ),
          Expanded(
            child: FeedTimeline(
              key: ValueKey((serverId.value, state.session)),
              posts: [
                for (final it in state.posts)
                  if (!hidden.contains(it.viewId) && !it.hasAnyTag(never)) it,
              ],
              loading: state.loading,
              emptyText: context.t.similar.nothingFound,
              onRefresh: feed.refresh,
              onLoadMore: feed.loadMore,
            ),
          ),
        ],
      ),
    );
  }
}
