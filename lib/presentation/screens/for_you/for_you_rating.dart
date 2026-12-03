import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Whether the posts below come from the "For you" feed: then the post
/// viewer shows a thumbs up and a thumbs down. Overridden by the feed.
final forYouRatingProvider = Provider<bool>((ref) => false);

/// Thumbs up (counts for the feed like a favorite, without being one) and
/// thumbs down (not interested: left out of the feed, counting against its
/// tags) for a post of the "For you" feed. Tapping a lit one takes it back.
class ForYouRating extends HookConsumerWidget {
  const ForYouRating({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final liked = feedback.isLiked(post);
    final hidden = feedback.isHidden(post);
    final t = context.t.forYou;

    Widget button({
      required String tooltip,
      required bool selected,
      required IconData icon,
      required IconData selectedIcon,
      required Color selectedColor,
      required VoidCallback onPressed,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: IconButton(
        style: IconButton.styleFrom(backgroundColor: Colors.black38),
        color: Colors.white,
        tooltip: tooltip,
        isSelected: selected,
        icon: Icon(icon),
        selectedIcon: Icon(selectedIcon, color: selectedColor),
        onPressed: onPressed,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          tooltip: t.like,
          selected: liked,
          icon: Icons.thumb_up_alt_outlined,
          selectedIcon: Icons.thumb_up_alt,
          selectedColor: Colors.lightGreenAccent.shade200,
          onPressed: () => liked ? feedback.unlike(post) : feedback.like(post),
        ),
        button(
          tooltip: t.notInterested,
          selected: hidden,
          icon: Icons.thumb_down_alt_outlined,
          selectedIcon: Icons.thumb_down_alt,
          selectedColor: Colors.redAccent.shade100,
          onPressed: () =>
              hidden ? feedback.unhide(post) : feedback.hide([post]),
        ),
      ],
    );
  }
}
