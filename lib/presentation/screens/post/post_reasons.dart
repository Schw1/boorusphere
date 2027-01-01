import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/screens/for_you/tag_choice_sheet.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Why [post] is in the "For you" feed, in its details: the tags it was
/// found with and the ones it fits the user's taste by, each for more, less
/// or none of it. Nothing for posts the feed didn't show.
class PostReasons extends HookConsumerWidget {
  const PostReasons({super.key, required this.post, required this.onSearch});

  final Post post;

  /// Opens a search for the tag on the post's server.
  final void Function(String tag) onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final foundWith = ref.watch(forYouSourcesStoreProvider).tagsOf(post.viewId);
    if (foundWith.isEmpty) return const SizedBox.shrink();
    final fits = ForYou.reasons(post, ref.watch(forYouAffinityProvider));
    final t = context.t.forYou;

    Widget row(String label, List<String> tags) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final tag in tags)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: iconOfTagChoice(feedback.choiceOf(tag)),
                  label: Text(tag),
                  tooltip: t.options,
                  onPressed: () => TagChoiceSheet.show(
                    context,
                    tag: tag,
                    onSearch: () => onSearch(tag),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return ListTile(
      title: Text(t.why.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(t.why.foundWith, foundWith),
          if (fits.isNotEmpty) row(t.why.fits, fits),
        ],
      ),
    );
  }
}
