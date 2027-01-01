import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/for_you/artist_feed.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/screens/for_you/artists_sheet.dart';
import 'package:boorusphere/presentation/screens/for_you/artists_tab.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_query_chips.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_server_menu.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_timeline.dart';
import 'package:boorusphere/presentation/screens/for_you/feedback_sheet.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Posts picked for the user ([ForYouFeed]), and new ones of their artists
/// ([ArtistFeed]), on the current server, another one or every booru.
@RoutePage()
class ForYouPage extends HookConsumerWidget {
  const ForYouPage({super.key, required this.session});
  final SearchSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serverStateProvider);
    final settingsRepo = ref.watch(settingsRepoProvider);
    // '' goes with the current server
    final choice = useState(settingsRepo.get(Setting.forYouServer, or: ''));
    final isOfAll = choice.value == ForYouFeed.all;
    final server = isOfAll
        ? null
        : servers.getById(
            servers.findById(choice.value)?.id ?? session.serverId,
          );
    final target = server?.id ?? ForYouFeed.all;
    final feed = ref.read(forYouFeedProvider(target).notifier);
    final artists = ref.read(artistFeedProvider(target).notifier);
    final loading = ref.watch(
      forYouFeedProvider(target).select((it) => it.loading),
    );
    final unseen = ref.watch(
      artistFeedProvider(target).select((it) => it.unseen),
    );
    final tabs = useTabController(initialLength: 2);
    final onArtists = useListenableSelector(tabs, () => tabs.index == 1);

    // Providers can't change while the page is being built.
    useEffect(() {
      unawaited(Future.microtask(feed.open));
      return () => unawaited(Future.microtask(feed.close));
    }, [feed]);
    // the artists are asked for once the feed is there, not along with it
    useEffect(() {
      if (!loading) unawaited(Future.microtask(artists.check));
      return null;
    }, [artists, loading]);
    // the app may be closed from the background without another word
    useOnAppLifecycleStateChange((_, current) {
      if (current != AppLifecycleState.resumed) unawaited(feed.save());
    });

    final t = context.t.forYou;
    return Scaffold(
      appBar: AppBar(
        title: Text('${t.title} · ${server?.name ?? t.allServers}'),
        actions: [
          FeedServerMenu(
            servers: servers,
            all: ForYouFeed.all,
            selected: target,
            onSelected: (id) {
              choice.value = id == session.serverId ? '' : id;
              settingsRepo.put(Setting.forYouServer, choice.value);
            },
          ),
          if (onArtists)
            IconButton(
              tooltip: t.artists.manage,
              icon: const Icon(Icons.manage_accounts_outlined),
              onPressed: () async {
                await ArtistsSheet.show(context);
                await artists.check();
              },
            )
          else ...[
            _OrderMenu(onChanged: feed.refresh),
            IconButton(
              tooltip: t.feedback,
              icon: const Icon(Icons.tune),
              onPressed: () async {
                final before = ForYouFeed.newShare(settingsRepo);
                await FeedbackSheet.show(context, server: server);
                if (ForYouFeed.newShare(settingsRepo) != before) {
                  await feed.refresh();
                }
              },
            ),
            IconButton(
              tooltip: t.refresh,
              icon: const Icon(Icons.refresh),
              onPressed: loading ? null : feed.refresh,
            ),
          ],
        ],
        bottom: TabBar(
          controller: tabs,
          tabs: [
            Tab(text: t.title),
            Tab(
              child: Badge(
                isLabelVisible: unseen > 0,
                label: Text(
                  '$unseen',
                  semanticsLabel: t.artists.newCount(n: unseen),
                ),
                offset: const Offset(18, -4),
                child: Text(t.artists.title),
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: tabs,
        children: [
          _FeedTab(key: ValueKey('feed $target'), target: target),
          ArtistsTab(key: ValueKey('artists $target'), target: target),
        ],
      ),
    );
  }
}

/// In which order the feed asks for posts.
class _OrderMenu extends HookConsumerWidget {
  const _OrderMenu({required this.onChanged});

  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final settingsRepo = ref.watch(settingsRepoProvider);
    final order = useState(ForYouOrder.of(settingsRepo));
    return PopupMenuButton<ForYouOrder>(
      tooltip: t.order,
      icon: Icon(switch (order.value) {
        ForYouOrder.newest => Icons.schedule,
        ForYouOrder.random => Icons.shuffle,
        ForYouOrder.mixed => Icons.shuffle_on_outlined,
      }),
      onSelected: (value) {
        if (value == order.value) return;
        order.value = value;
        settingsRepo.put(Setting.forYouOrder, value.name);
        onChanged();
      },
      itemBuilder: (context) => [
        for (final (value, label) in [
          (ForYouOrder.newest, t.orderNewest),
          (ForYouOrder.random, t.orderRandom),
          (ForYouOrder.mixed, t.orderMixed),
        ])
          CheckedPopupMenuItem(
            value: value,
            checked: value == order.value,
            child: Text(label),
          ),
      ],
    );
  }
}

class _FeedTab extends HookConsumerWidget {
  const _FeedTab({super.key, required this.target});

  final String target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    useAutomaticKeepAlive();
    final t = context.t.forYou;
    final state = ref.watch(forYouFeedProvider(target));
    final feed = ref.read(forYouFeedProvider(target).notifier);
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final rating = ref.watch(
      serverSettingStateProvider.select((it) => it.searchRating.name),
    );
    // Posts marked as not interesting or with a "never" tag are kept, so
    // taking that back shows them again.
    final hidden = feedback.hiddenKeys;
    final never = feedback.tagsWith(ForYouTagChoice.never).toSet();
    final posts = [
      // for another rating: not even until the new feed is there
      if (state.rating == rating)
        for (final post in state.posts)
          if (!hidden.contains(post.viewId) && !post.hasAnyTag(never)) post,
    ];

    return Column(
      children: [
        FeedQueryChips(
          queries: state.queries,
          showServer: target == ForYouFeed.all,
          leading: state.hasPrevious
              ? ActionChip(
                  avatar: const Icon(Icons.undo),
                  label: Text(t.previous),
                  onPressed: feed.goBack,
                )
              : null,
        ),
        Expanded(
          child: FeedTimeline(
            // another list starts where it was left, not at the old place
            key: ValueKey(state.session),
            posts: posts,
            loading: state.loading || state.rating != rating,
            emptyText: state.noInterests ? t.noInterests : t.nothingFound,
            onRefresh: feed.refresh,
            onLoadMore: feed.loadMore,
            onShown: feed.markShown,
            onStay: feed.stayAt,
            startAt: state.anchor,
          ),
        ),
      ],
    );
  }
}
