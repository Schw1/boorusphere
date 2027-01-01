import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_rating.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_badges.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Buttons at the side of the post viewer, as the toolbar has no room: the
/// other versions of the picture, if the timeline hides them, "More like
/// this", and the thumbs for posts of a feed.
class PostSideButtons extends HookConsumerWidget {
  const PostSideButtons({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = useValueListenable(
      ref.watch(timelineControllerProvider).variants,
    );
    final variants = tiles[post.viewId];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (variants != null && variants.others.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: IconButton(
              style: IconButton.styleFrom(backgroundColor: Colors.black38),
              color: Colors.white,
              tooltip: context.t.variants.more,
              icon: SizedBox.square(
                dimension: 24,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '+${variants.others.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              ),
              onPressed: () => openVariants(context, ref, variants),
            ),
          ),
        if (post.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: IconButton(
              style: IconButton.styleFrom(backgroundColor: Colors.black38),
              color: Colors.white,
              tooltip: context.t.similar.title,
              icon: const Icon(Icons.auto_awesome_motion_outlined),
              onPressed: () => context.router.push(SimilarRoute(post: post)),
            ),
          ),
        if (ref.watch(forYouRatingProvider)) ForYouRating(post: post),
      ],
    );
  }
}
