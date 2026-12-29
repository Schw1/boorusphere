part of 'for_you_page.dart';

/// A tag of the feed above it: tap to search for it, the button for more,
/// less or none of it. Discovered tags and tags the user wants more or
/// less of are marked.
class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.query,
    required this.showServer,
    required this.choice,
    required this.onSearch,
    required this.onOptions,
  });

  final _Query query;
  final bool showServer;
  final ForYouTagChoice? choice;
  final VoidCallback onSearch;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final t = context.t.forYou;
    final tags = query.tags.join(' + ');
    final label = showServer ? '$tags · ${query.server.name}' : tags;
    final Widget? avatar = switch (choice) {
      ForYouTagChoice.more => const Icon(Icons.thumb_up_alt_outlined),
      ForYouTagChoice.less => const Icon(Icons.trending_down),
      _ when query.discovered => const Icon(Icons.explore_outlined),
      _ => null,
    };
    final chip = InputChip(
      avatar: avatar,
      label: Text(label),
      onPressed: onSearch,
      onDeleted: onOptions,
      deleteIcon: const Icon(Icons.more_horiz, size: 18),
      deleteButtonTooltipMessage: t.options,
    );
    return query.discovered
        ? Tooltip(message: t.discovered, child: chip)
        : chip;
  }
}

/// Search, more, less or none of one tag of the feed.
class _TagSheet extends ConsumerWidget {
  const _TagSheet({
    required this.query,
    required this.onSearch,
    required this.onNever,
  });

  final _Query query;
  final VoidCallback onSearch;
  final VoidCallback onNever;

  static Future<void> show(
    BuildContext context, {
    required _Query query,
    required VoidCallback onSearch,
    required VoidCallback onNever,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) =>
        _TagSheet(query: query, onSearch: onSearch, onNever: onNever),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    final choice = feedback.choiceOf(query.tag);

    Future<void> choose(ForYouTagChoice? value) async {
      Navigator.of(context).pop();
      await feedback.setTag(query.tag, value);
      if (value == ForYouTagChoice.never) onNever();
    }

    Widget option(ForYouTagChoice value, IconData icon, String title) =>
        ListTile(
          leading: Icon(icon),
          title: Text(title),
          trailing: choice == value ? const Icon(Icons.check) : null,
          // the chosen one again: back to normal
          onTap: () => choose(choice == value ? null : value),
        );

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              query.tag,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: switch (query.companion) {
              _ when query.discovered => Text(t.discovered),
              final companion? => Text(t.pairedWith(tag: companion)),
              null => null,
            },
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

/// Everything the user told the feed, to take back; what it learns from,
/// and tags that are probably why posts were marked as not interesting.
class _FeedbackSheet extends HookConsumerWidget {
  const _FeedbackSheet({required this.basis, required this.blocked});

  final _Basis basis;
  final Set<String> blocked;

  /// Suspects shown at most.
  static const _suspects = 10;

  static Future<void> show(
    BuildContext context, {
    required _Basis basis,
    required Set<String> blocked,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _FeedbackSheet(basis: basis, blocked: blocked),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final settingsRepo = ref.watch(settingsRepoProvider);
    final newShare = useState(ForYouPage._newShare(settingsRepo));
    final sections = [
      (t.feedbackMore, feedback.tagsWith(ForYouTagChoice.more)),
      (t.feedbackLess, feedback.tagsWith(ForYouTagChoice.less)),
      (t.feedbackNever, feedback.tagsWith(ForYouTagChoice.never)),
    ];
    final suspects = ForYou.suspects(
      basis.all,
      taste: feedback.taste(),
      blocked: blocked,
    ).take(_suspects).toList();
    final liked = feedback.likedCount;
    final hidden = feedback.hiddenCount;
    final learned = basis.all.length;
    final empty =
        sections.every((it) => it.$2.isEmpty) && liked == 0 && hidden == 0;
    final textTheme = Theme.of(context).textTheme;

    Widget section(String title, List<String> tags) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final tag in tags)
                InputChip(
                  label: Text(tag),
                  onDeleted: () => feedback.setTag(tag, null),
                  deleteButtonTooltipMessage: t.forget,
                ),
            ],
          ),
        ],
      ),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(t.feedback, style: textTheme.titleMedium)),
            if (learned > 0)
              ListTile(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: Text(t.learnedFrom(n: learned)),
                subtitle: Text(
                  [
                    if (basis.favorites.isNotEmpty)
                      t.learnedFavorites(n: basis.favorites.length),
                    if (basis.sent.isNotEmpty)
                      t.learnedSent(n: basis.sent.length),
                    if (basis.library.isNotEmpty)
                      t.learnedLibrary(n: basis.library.length),
                    if (basis.liked.isNotEmpty)
                      t.learnedLiked(n: basis.liked.length),
                  ].join(' · '),
                ),
              ),
            ListTile(
              title: Text(t.newShare(percent: newShare.value)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Slider(
                    value: newShare.value.toDouble(),
                    max: ForYouPage._maxNewShare.toDouble(),
                    divisions: ForYouPage._maxNewShare ~/ 5,
                    label: '${newShare.value} %',
                    onChanged: (value) => newShare.value = value.round(),
                    onChangeEnd: (value) =>
                        settingsRepo.put(Setting.forYouNewShare, value.round()),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Text(t.familiar), Text(t.unfamiliar)],
                  ),
                ],
              ),
            ),
            if (empty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(t.feedbackEmpty),
              ),
            for (final (title, tags) in sections)
              if (tags.isNotEmpty) section(title, tags),
            if (suspects.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.suspects, style: textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(t.suspectsDesc, style: textTheme.bodySmall),
                  ],
                ),
              ),
              for (final (tag, count) in suspects)
                ListTile(
                  dense: true,
                  title: Text(tag),
                  subtitle: Text(t.suspectCount(n: count)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: t.less,
                        icon: const Icon(Icons.trending_down),
                        onPressed: () =>
                            feedback.setTag(tag, ForYouTagChoice.less),
                      ),
                      IconButton(
                        tooltip: t.never,
                        icon: const Icon(Icons.block),
                        onPressed: () =>
                            feedback.setTag(tag, ForYouTagChoice.never),
                      ),
                    ],
                  ),
                ),
            ],
            if (liked > 0)
              ListTile(
                leading: const Icon(Icons.thumb_up_alt_outlined),
                title: Text(t.feedbackLiked(n: liked)),
                trailing: TextButton(
                  onPressed: feedback.clearLiked,
                  child: Text(t.forgetAll),
                ),
              ),
            if (hidden > 0)
              ListTile(
                leading: const Icon(Icons.thumb_down_outlined),
                title: Text(t.feedbackHidden(n: hidden)),
                trailing: TextButton(
                  onPressed: feedback.clearHidden,
                  child: Text(t.showAgain),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
