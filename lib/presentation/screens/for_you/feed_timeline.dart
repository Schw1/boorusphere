import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_rating.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/notice_card.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_badges.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_selection.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

/// The posts of a feed: with thumbs in the post viewer, versions of a
/// picture as one tile, and more on scrolling down.
class FeedTimeline extends HookConsumerWidget {
  const FeedTimeline({
    super.key,
    required this.posts,
    required this.loading,
    required this.emptyText,
    required this.onRefresh,
    required this.onLoadMore,
    this.onShown,
    this.onStay,
    this.startAt = '',
    this.isNew,
  });

  final List<Post> posts;
  final bool loading;

  /// Shown when there are no posts and none are coming.
  final String emptyText;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLoadMore;

  /// Called for each post that comes near the screen, with the versions
  /// that are hidden behind it.
  final void Function(Post post)? onShown;

  /// Called with the first post on the screen whenever scrolling ends.
  final void Function(Post post)? onStay;

  /// `Post.viewId` of the post to start at.
  final String startAt;

  /// Marks posts as new.
  final bool Function(Post post)? isNew;

  /// Index of the first tile that is at least partly on the screen.
  static int? _firstVisible(AutoScrollController controller) {
    int? first;
    for (final MapEntry(key: index, value: tag) in controller.tagMap.entries) {
      if (first != null && index >= first) continue;
      final box = tag.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
      if (top.offset + box.size.height > controller.offset) first = index;
    }
    return first;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    final scrollController = useMemoized(AutoScrollController.new);
    useEffect(() => scrollController.dispose, [scrollController]);
    final variants = PostVariants.collapse(posts);
    final tiles = [for (final it in variants) it.post];
    final byPost = {for (final it in variants) it.post.viewId: it};

    useEffect(() {
      final index = variants.indexWhere(
        (it) => it.all.any((post) => post.viewId == startAt),
      );
      if (index > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!scrollController.hasClients) return;
          scrollController.scrollToIndex(
            index,
            duration: const Duration(milliseconds: 1),
            preferPosition: AutoScrollPosition.begin,
          );
        });
      }
      return null;
    }, const []);

    // the timeline controller calls the latest one
    final loadMore = useRef(onLoadMore);
    loadMore.value = onLoadMore;

    if (tiles.isEmpty) {
      return loading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: NoticeCard(
                icon: const Icon(Icons.auto_awesome_outlined),
                margin: const EdgeInsets.all(32),
                children: Text(emptyText),
              ),
            );
    }

    return ProviderScope(
      overrides: [
        forYouRatingProvider.overrideWithValue(true),
        timelineControllerProvider.overrideWith(
          (ref) => TimelineController(
            scrollController: scrollController,
            onLoadMore: () => loadMore.value(),
          ),
        ),
      ],
      child: PostSelectionScope(
        posts: () => tiles,
        actions: [
          PostSelectionAction(
            icon: Icons.thumb_down_outlined,
            tooltip: context.t.forYou.notInterested,
            onPressed: (context, selected) => feedback.hide(selected),
          ),
        ],
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            final index = _firstVisible(scrollController);
            if (index != null && index < tiles.length) {
              onStay?.call(tiles[index]);
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: CustomScrollView(
              controller: scrollController,
              slivers: [
                SliverSafeArea(
                  top: false,
                  sliver: SliverPadding(
                    padding: const EdgeInsets.all(10),
                    sliver: Timeline(
                      posts: tiles,
                      onShown: (post) =>
                          byPost[post.viewId]?.all.forEach(onShown ?? (_) {}),
                      badgeOf: (post) => _badge(context, byPost[post.viewId]!),
                    ),
                  ),
                ),
                if (loading)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget? _badge(BuildContext context, PostVariants variants) {
    final marks = [
      if (isNew?.call(variants.post) ?? false)
        PostBadge(
          label: context.t.forYou.artists.kNew,
          color: Theme.of(context).colorScheme.primary,
        ),
      if (variants.others.isNotEmpty) VariantsBadge(variants: variants),
    ];
    if (marks.isEmpty) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: marks,
    );
  }
}
