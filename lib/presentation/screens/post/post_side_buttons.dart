import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_rating.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Buttons at the side of the post viewer, as the toolbar has no room:
/// "More like this", and the thumbs for posts of a feed.
class PostSideButtons extends ConsumerWidget {
  const PostSideButtons({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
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
