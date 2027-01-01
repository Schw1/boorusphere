import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/legacy.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

final timelineControllerProvider =
    ChangeNotifierProvider.autoDispose<TimelineController>(
      (ref) => throw UnimplementedError(),
    );

class TimelineController extends ChangeNotifier {
  TimelineController({
    required this.scrollController,
    this.onLoadMore,
    ValueNotifier<Map<String, PostVariants>>? variants,
  }) : variants = variants ?? ValueNotifier(const {}) {
    scrollController.addListener(_autoLoadMore);
  }

  final AutoScrollController scrollController;
  final Future<void> Function()? onLoadMore;

  /// The tiles by `Post.viewId` of the post on each, if versions of a
  /// picture are one tile; empty otherwise. For the post viewer: it shows
  /// the button for the other versions, and the posts loaded meanwhile. Set
  /// after the timeline was built, as the viewer isn't below it.
  final ValueNotifier<Map<String, PostVariants>> variants;

  Future<void> _autoLoadMore() async {
    if (!scrollController.hasClients) return;
    if (scrollController.position.extentAfter < 200) {
      await onLoadMore?.call();
    }
  }

  void scrollTo(int index) {
    if (!scrollController.hasClients) return;

    scrollController.scrollToIndex(index);
  }

  @override
  void dispose() {
    scrollController.removeListener(_autoLoadMore);
    super.dispose();
  }
}
