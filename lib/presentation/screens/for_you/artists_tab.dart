import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/for_you/artist_feed.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_query_chips.dart';
import 'package:boorusphere/presentation/screens/for_you/feed_timeline.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// New posts of the user's artists, and the older ones after them.
class ArtistsTab extends HookConsumerWidget {
  const ArtistsTab({super.key, required this.target});

  final String target;

  /// Where the posts of [artist] are from; '' without any (then the search
  /// falls back to the first server).
  static String _serverOf(String artist, List<Post> posts) =>
      posts
          .where((it) => ForYouArtists.artistsOf(it).contains(artist))
          .map((it) => it.serverId)
          .firstOrNull ??
      '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou.artists;
    final state = ref.watch(artistFeedProvider(target));
    final feed = ref.read(artistFeedProvider(target).notifier);

    useEffect(() {
      unawaited(Future.microtask(feed.check));
      return null;
    }, [feed]);
    // on the screen: the new posts aren't news anymore
    useEffect(() {
      if (!state.loading) unawaited(Future.microtask(feed.markVisited));
      return null;
    }, [feed, state.loading]);

    final chips = [
      for (final artist in state.artists)
        InputChip(
          avatar: artist.followed ? const Icon(Icons.favorite) : null,
          label: state.withNew.contains(artist.name)
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Text(artist.name),
                    Badge(backgroundColor: context.colorScheme.primary),
                  ],
                )
              : Text(artist.name),
          tooltip: state.withNew.contains(artist.name) ? t.hasNew : null,
          onPressed: () => _ArtistSheet.show(
            context,
            name: artist.name,
            serverId: target == ForYouFeed.all
                ? _serverOf(artist.name, state.posts)
                : target,
          ),
        ),
    ];
    return Column(
      children: [
        if (chips.isNotEmpty) ChipRow(children: chips),
        Expanded(
          child: FeedTimeline(
            posts: state.posts,
            loading: state.loading || !state.checked,
            emptyText: state.artists.isEmpty ? t.empty : t.nothingFound,
            onRefresh: () => feed.check(wants: true),
            onLoadMore: feed.loadMore,
            isNew: (post) => state.newKeys.contains(post.viewId),
          ),
        ),
      ],
    );
  }
}

/// Search for an artist, follow or hide them.
class _ArtistSheet extends ConsumerWidget {
  const _ArtistSheet({required this.name, required this.onSearch});

  final String name;
  final VoidCallback onSearch;

  static Future<void> show(
    BuildContext context, {
    required String name,
    required String serverId,
  }) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _ArtistSheet(
      name: name,
      onSearch: () => context.router.push(
        HomeRoute(
          session: SearchSession(serverId: serverId, query: name),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.forYou;
    final store = ref.watch(forYouArtistsStoreProvider);
    final followed = store.choiceOf(name) == ArtistChoice.follow;
    void then(VoidCallback action) {
      Navigator.of(context).pop();
      action();
    }

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(name, style: Theme.of(context).textTheme.titleMedium),
          ),
          ListTile(
            leading: const Icon(Icons.search),
            title: Text(t.search),
            onTap: () => then(onSearch),
          ),
          ListTile(
            leading: Icon(
              followed ? Icons.heart_broken_outlined : Icons.favorite_outline,
            ),
            title: Text(followed ? t.artists.unfollow : t.artists.follow),
            onTap: () => then(
              () => store.choose(name, followed ? null : ArtistChoice.follow),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: Text(t.artists.hide),
            onTap: () => then(() => store.choose(name, ArtistChoice.hide)),
          ),
        ],
      ),
    );
  }
}
