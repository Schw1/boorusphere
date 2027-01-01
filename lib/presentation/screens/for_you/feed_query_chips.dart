import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/for_you/tag_choice_sheet.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The searches of a feed above it, after [leading]: tap to search for one,
/// the button for more, less or none of its tag. Discovered tags and tags
/// the user wants more or less of are marked.
class FeedQueryChips extends HookConsumerWidget {
  const FeedQueryChips({
    super.key,
    required this.queries,
    this.leading,
    this.showServer = false,
  });

  final List<FeedQuery> queries;
  final Widget? leading;
  final bool showServer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final shown = [
      for (final it in queries)
        if (!it.tags.any(
          (tag) => feedback.choiceOf(tag) == ForYouTagChoice.never,
        ))
          it,
    ];
    final leading = this.leading;
    if (shown.isEmpty && leading == null) return const SizedBox.shrink();
    return ChipRow(
      children: [
        ?leading,
        for (final it in shown) _chip(context, feedback, it),
      ],
    );
  }

  Widget _chip(BuildContext context, ForYouFeedback feedback, FeedQuery query) {
    final t = context.t.forYou;
    void search() => context.router.push(
      HomeRoute(
        session: SearchSession(serverId: query.server.id, query: query.text),
      ),
    );
    final tags = query.tags.join(' + ');
    final companion = query.companion;
    final chip = InputChip(
      avatar:
          iconOfTagChoice(feedback.choiceOf(query.tag)) ??
          (query.discovered ? const Icon(Icons.explore_outlined) : null),
      label: Text(showServer ? '$tags · ${query.server.name}' : tags),
      onPressed: search,
      onDeleted: () => TagChoiceSheet.show(
        context,
        tag: query.tag,
        subtitle: query.discovered
            ? t.discovered
            : companion == null
            ? null
            : t.pairedWith(tag: companion),
        onSearch: search,
      ),
      deleteIcon: const Icon(Icons.more_horiz, size: 18),
      deleteButtonTooltipMessage: t.options,
    );
    return query.discovered
        ? Tooltip(message: t.discovered, child: chip)
        : chip;
  }
}

/// Chips in one line that scrolls.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final it in children)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(child: it),
          ),
      ],
    ),
  );
}
