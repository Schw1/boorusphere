import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_searcher.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_basis_state.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Everything the user told the feed, to take back; what it learns from,
/// and tags that are probably why posts were marked as not interesting.
class FeedbackSheet extends HookConsumerWidget {
  const FeedbackSheet({super.key, required this.server});

  /// The server the feed is for, null for every booru.
  final Server? server;

  /// Suspects shown at most.
  static const _suspects = 10;

  static Future<void> show(BuildContext context, {required Server? server}) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => FeedbackSheet(server: server),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    ref.watch(forYouBasisProvider);
    final basis = ref.read(forYouBasisProvider.notifier).of(server);
    final liking = basis.posts;
    final settingsRepo = ref.watch(settingsRepoProvider);
    final newShare = useState(ForYouFeed.newShare(settingsRepo));
    final sections = [
      (t.feedbackMore, feedback.tagsWith(ForYouTagChoice.more)),
      (t.feedbackLess, feedback.tagsWith(ForYouTagChoice.less)),
      (t.feedbackNever, feedback.tagsWith(ForYouTagChoice.never)),
    ];
    final suspects = ForYou.suspects(
      liking,
      taste: feedback.taste(),
      blocked: ref.read(feedSearcherProvider).blockedOn(server),
    ).take(_suspects).toList();
    final liked = feedback.likedCount;
    final hidden = feedback.hiddenCount;
    final learned = {for (final it in liking) ForYou.keyOf(it)}.length;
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
                    if (basis.downloads.isNotEmpty)
                      t.learnedDownloads(n: basis.downloads.length),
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
                    max: ForYouFeed.maxNewShare.toDouble(),
                    semanticFormatterCallback: (value) => '${value.round()} %',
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
