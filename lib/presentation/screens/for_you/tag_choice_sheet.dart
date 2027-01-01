import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Search, more, less or none of a [tag] in the "For you" feed.
class TagChoiceSheet extends ConsumerWidget {
  const TagChoiceSheet({
    super.key,
    required this.tag,
    required this.onSearch,
    this.subtitle,
  });

  final String tag;
  final String? subtitle;
  final VoidCallback onSearch;

  static Future<void> show(
    BuildContext context, {
    required String tag,
    required VoidCallback onSearch,
    String? subtitle,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) =>
        TagChoiceSheet(tag: tag, subtitle: subtitle, onSearch: onSearch),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    final choice = feedback.choiceOf(tag);
    final subtitle = this.subtitle;

    Widget option(ForYouTagChoice value, IconData icon, String title) =>
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          trailing: choice == value ? const Icon(Icons.check) : null,
          onTap: () {
            Navigator.of(context).pop();
            // the chosen one again: back to normal
            feedback.setTag(tag, choice == value ? null : value);
          },
        );

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(tag, style: Theme.of(context).textTheme.titleMedium),
            subtitle: subtitle == null ? null : Text(subtitle),
          ),
          ListTile(
            leading: const Icon(Icons.search),
            title: Text(t.search),
            onTap: () {
              Navigator.of(context).pop();
              onSearch();
            },
          ),
          option(ForYouTagChoice.more, Icons.thumb_up_alt_outlined, t.more),
          option(ForYouTagChoice.less, Icons.trending_down, t.less),
          option(ForYouTagChoice.never, Icons.block, t.never),
        ],
      ),
    );
  }
}

/// The icon of what the user chose for a tag, null for nothing.
Widget? iconOfTagChoice(ForYouTagChoice? choice) => switch (choice) {
  ForYouTagChoice.more => const Icon(Icons.thumb_up_alt_outlined),
  ForYouTagChoice.less => const Icon(Icons.trending_down),
  ForYouTagChoice.never => const Icon(Icons.block),
  null => null,
};
