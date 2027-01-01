import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/fullscreen_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/routes/slide_page_route.dart';
import 'package:boorusphere/presentation/screens/post/hooks/precache_posts.dart';
import 'package:boorusphere/presentation/screens/post/post_archive.dart';
import 'package:boorusphere/presentation/screens/post/post_image.dart';
import 'package:boorusphere/presentation/screens/post/post_side_buttons.dart';
import 'package:boorusphere/presentation/screens/post/post_toolbox.dart';
import 'package:boorusphere/presentation/screens/post/post_unknown.dart';
import 'package:boorusphere/presentation/screens/post/post_video.dart';
import 'package:boorusphere/presentation/utils/entity/content.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/utils/hooks/extended_page_controller.dart';
import 'package:boorusphere/presentation/widgets/slidefade_visibility.dart';
import 'package:boorusphere/presentation/widgets/styled_overlay_region.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class PostViewer extends HookConsumerWidget {
  const PostViewer({
    super.key,
    required this.initial,
    required this.posts,
    this.ofTimeline = true,
  });

  final int initial;
  final Iterable<Post> posts;

  /// Whether [posts] are those of the timeline below: then it scrolls
  /// along, and loads more at the end.
  final bool ofTimeline;

  static void open(
    BuildContext context, {
    required int index,
    required Iterable<Post> posts,
    bool ofTimeline = true,
  }) {
    context.navigator.push(
      SlidePageRoute(
        opaque: false,
        type: SlidePageType.close,
        builder: (_) {
          return UncontrolledProviderScope(
            container: ProviderScope.containerOf(context),
            child: PostViewer(
              initial: index,
              posts: posts,
              ofTimeline: ofTimeline,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timelineController = ref.watch(timelineControllerProvider);
    const loadMoreThreshold = 90;
    final currentPage = useState(initial);
    final pageController = useExtendedPageController(
      initialPage: currentPage.value,
    );
    final fullscreen = ref.watch(fullscreenStateProvider);

    // A timeline that puts versions together gives a new list whenever it
    // loads more. What is shown stays, even if the timeline drops it (after
    // a thumbs down): otherwise the page would change under the user.
    final variants = useValueListenable(timelineController.variants);
    final grown = useRef<List<Post>?>(null);
    if (ofTimeline && variants.isNotEmpty) {
      final shown = grown.value ??= this.posts.toList();
      final known = {for (final it in shown) it.viewId};
      shown.addAll([
        for (final it in variants.values)
          if (!known.contains(it.post.viewId)) it.post,
      ]);
    }
    final posts = grown.value ?? this.posts;

    final post = posts.isEmpty
        ? Post.empty
        : posts.elementAt(currentPage.value);
    final showAppbar = useState(true);
    final isLoadingMore = useState(false);
    final loadMore = ofTimeline ? timelineController.onLoadMore : null;
    final loadOriginal = ref.watch(
      contentSettingStateProvider.select((it) => it.loadOriginal),
    );
    final precachePosts = usePrecachePosts(ref, posts);

    useEffect(() {
      showAppbar.value = !fullscreen;
    }, [fullscreen]);

    useEffect(() {
      if (ofTimeline) {
        Future(() => timelineController.scrollTo(currentPage.value));
      }
      WakelockPlus.enable();
      return WakelockPlus.disable;
    }, []);

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) async {
        ref.read(fullscreenStateProvider.notifier).reset();
        context.scaffoldMessenger.removeCurrentSnackBar();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: StyledOverlayRegion(
          nightMode: true,
          child: Stack(
            children: [
              ExtendedImageGesturePageView.builder(
                controller: pageController,
                onPageChanged: (index) async {
                  SchedulerBinding.instance.addPostFrameCallback((timeStamp) {
                    if (context.mounted) {
                      currentPage.value = index;
                    }
                  });
                  if (ofTimeline) timelineController.scrollTo(index);
                  context.scaffoldMessenger.hideCurrentSnackBar();
                  if (loadMore == null) return;

                  final offset = index + 1;
                  final threshold =
                      posts.length / 100 * (100 - loadMoreThreshold);
                  if (offset + threshold > posts.length - 1) {
                    isLoadingMore.value = true;
                    await loadMore();
                    await Future.delayed(kThemeAnimationDuration, () {
                      if (context.mounted) {
                        isLoadingMore.value = false;
                      }
                    });
                  }
                },
                itemCount: posts.length,
                itemBuilder: (context, index) {
                  precachePosts(index, loadOriginal);

                  final post = posts.elementAt(index);
                  final Widget widget = switch (post.content.type) {
                    PostType.photo =>
                      post.isArchive
                          ? PostArchive(post: post)
                          : PostImage(post: post),
                    PostType.video => PostVideo(
                      post: post,
                      onToolboxVisibilityChange: (visible) {
                        showAppbar.value = visible;
                      },
                    ),
                    PostType.unsupported => PostUnknown(post: post),
                  };
                  return HeroMode(
                    enabled: index == currentPage.value,
                    child: ClipRect(child: widget),
                  );
                },
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SlideFadeVisibility(
                  direction: HidingDirection.toTop,
                  visible: showAppbar.value,
                  child: _PostAppBar(
                    subtitle: post.describeTags,
                    title: isLoadingMore.value
                        ? context.t.postViewer.positionLoading(
                            current: currentPage.value + 1,
                          )
                        : context.t.postViewer.position(
                            current: currentPage.value + 1,
                            total: posts.length,
                          ),
                  ),
                ),
              ),
              if (posts.isNotEmpty)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 8,
                  child: Center(
                    child: SlideFadeVisibility(
                      direction: HidingDirection.toEnd,
                      visible: !fullscreen,
                      child: PostSideButtons(post: post),
                    ),
                  ),
                ),
              if (!post.content.isVideo)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: SlideFadeVisibility(
                    direction: HidingDirection.toBottom,
                    visible: !fullscreen,
                    child: PostToolbox(post),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _PostAppBar({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomLeft,
          colors: [Colors.black54, Colors.transparent],
        ),
      ),
      child: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w300),
              ),
            ),
            Text(subtitle, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 64);
}
