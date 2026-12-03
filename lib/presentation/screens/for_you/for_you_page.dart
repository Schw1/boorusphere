import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_rating.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/notice_card.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_selection.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

/// In which order the feed asks for each tag's posts: newest first, at
/// random (from all of the tag's posts, old ones too), or some tags one
/// way and some the other. Only for the feed; searches keep their own.
enum ForYouOrder { newest, random, mixed }

/// One search of the feed: a tag on a server, and the next page to load.
/// A [discovered] tag is a new one the feed came across ([ForYou.discover]).
/// A [random] search asks for a random order, kept by its [seed].
class _Query {
  _Query(
    this.tag,
    this.server,
    this.page, {
    this.discovered = false,
    this.random = false,
    this.seed = 0,
  });

  final String tag;
  final Server server;
  final bool discovered;
  final bool random;
  final int seed;
  int page;
  bool done = false;
}

/// What the feed learns from: posts the user likes, by where they come
/// from.
class _Basis {
  const _Basis({
    this.favorites = const [],
    this.sent = const [],
    this.library = const [],
    this.liked = const [],
  });

  static const none = _Basis();

  final List<Post> favorites;

  /// Sent to Monbooru from the app.
  final List<Post> sent;

  /// A sample of the Monbooru library.
  final List<Post> library;

  /// With a thumbs up.
  final List<Post> liked;

  List<Post> get all => [...favorites, ...sent, ...library, ...liked];

  _Basis where(bool Function(Post) test) => _Basis(
    favorites: favorites.where(test).toList(),
    sent: sent.where(test).toList(),
    library: library.where(test).toList(),
    liked: liked.where(test).toList(),
  );
}

/// Posts of the current server for the tags the user is into, taken from
/// their favorites, what they sent to Monbooru, their Monbooru library and
/// what they gave a thumbs up. Each refresh picks a few of those tags anew, plus one the feed
/// discovers among their results. The user can ask for more, less or none
/// of a tag and hide posts.
@RoutePage()
class ForYouPage extends HookConsumerWidget {
  const ForYouPage({super.key, required this.session});
  final SearchSession session;

  /// With fewer posts of the chosen server, other servers' posts count.
  static const _minSameServer = 5;

  /// Which servers the feed searches, for this app session: null = the
  /// current one, [allServers] = every booru, else a server id.
  static final choice = ValueNotifier<String?>(null);
  static const allServers = '*';

  /// Result pages a search starts at (one of the first few, at random).
  static const _startPages = 4;

  /// Discovered tags searched besides the picked ones: about one in five.
  static int _discoverCount(int picked) => (picked / 4).ceil();

  /// A random sample of this many posts of the user's Monbooru library
  /// counts like favorites: what they keep there is what they like. It's
  /// fetched in pages of [_libraryPage].
  static const _librarySize = 300;
  static const _libraryPage = 100;

  /// The sample is kept this long, so a refresh doesn't fetch it again; a
  /// failed fetch is tried again after [_libraryRetry], and the feed waits
  /// at most [_libraryTimeout] for it.
  static const _libraryKeep = Duration(minutes: 30);
  static const _libraryRetry = Duration(minutes: 5);
  static const _libraryTimeout = Duration(seconds: 10);

  /// The last sample, for the Monbooru servers it was taken from.
  static ({String servers, DateTime at, bool ok, List<Post> posts})? _library;

  /// Boorus for "all servers": not nhentai (other tags) and not Monbooru
  /// (what's there is already saved).
  static bool _isBooru(Server server) =>
      !NhentaiJsonParser.isNhentai(server) &&
      !MonbooruJsonParser.isMonbooru(server);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serverStateProvider);
    final chosen = useValueListenable(choice);
    final all = chosen == allServers;
    final server = servers.getById(
      chosen == null || all ? session.serverId : chosen,
    );
    final scrollController = useMemoized(AutoScrollController.new);
    useEffect(() => scrollController.dispose, [scrollController]);

    final queries = useState<List<_Query>>(const []);
    final posts = useState<List<Post>>(const []);
    final loading = useState(true);
    final error = useState(false);
    final noInterests = useState(false);
    final lastPicked = useRef<Set<String>>({});
    // what the feed learned from, for the feedback sheet
    final basis = useRef<_Basis>(_Basis.none);
    // md5 of posts the user already has in Monbooru (that the feed knows
    // of): left out of the feed
    final owned = useRef<Set<String>>({});
    final lastDiscovered = useRef<Set<String>>({});
    final random = useMemoized(Random.new);
    final feedback = ref.watch(forYouFeedbackStoreProvider);
    useListenable(feedback.changes);
    final settingsRepo = ref.watch(settingsRepoProvider);
    final order = useState(
      ForYouOrder.values.asNameMap()[settingsRepo.get(
            Setting.forYouOrder,
            or: ForYouOrder.mixed.name,
          )] ??
          ForYouOrder.mixed,
    );

    Set<String> blockedTags(Server server) => ref
        .read(tagsBlockerStateProvider)
        .values
        .where((it) => it.serverId.isEmpty || it.serverId == server.id)
        .map((it) => it.name)
        .toSet();

    bool isNhentaiPost(Post post) {
      final s = servers.findById(post.serverId);
      return s != null && NhentaiJsonParser.isNhentai(s);
    }

    bool isMonbooruPost(Post post) {
      final s = servers.findById(post.serverId);
      return s != null && MonbooruJsonParser.isMonbooru(s);
    }

    /// A random sample of the Monbooru library, kept for a while.
    Future<List<Post>> library() async {
      final monbooru = servers.where(MonbooruJsonParser.isMonbooru).toList();
      if (monbooru.isEmpty) return const [];
      final key = [for (final it in monbooru) it.id].join('\n');
      final cached = _library;
      if (cached != null && cached.servers == key) {
        final age = DateTime.now().difference(cached.at);
        if (age < (cached.ok ? _libraryKeep : _libraryRetry)) {
          return cached.posts;
        }
      }
      final settings = ref.read(serverSettingStateProvider);
      final pages = max(
        1,
        (_librarySize / _libraryPage / monbooru.length).ceil(),
      );
      // one seed for all pages, so they don't repeat each other
      final seed = 1 + random.nextInt(0x7ffffffe);
      Future<List<Post>?> page(Server server, int n) async {
        try {
          return (await ref
                  .read(imageboardRepoProvider(server))
                  .getPage(
                    PageOption(
                      limit: _libraryPage,
                      searchRating: settings.searchRating,
                      random: true,
                      seed: seed,
                    ),
                    n,
                  ))
              .toList();
        } catch (_) {
          return null;
        }
      }

      List<List<Post>?>? fetched;
      try {
        fetched = await Future.wait([
          for (final server in monbooru)
            for (var n = 0; n < pages; n++) page(server, n),
        ]).timeout(_libraryTimeout);
      } on TimeoutException {
        fetched = null;
      }
      final ok = fetched != null && fetched.any((it) => it != null);
      final posts = [...?fetched?.expand((it) => it ?? const <Post>[])];
      _library = (
        servers: key,
        at: DateTime.now(),
        ok: ok,
        // Monbooru not reachable: the last sample, if there is one
        posts: ok ? posts : cached?.posts ?? const [],
      );
      return _library!.posts;
    }

    /// What the feed learns from, each source on its own.
    Future<_Basis> source() async {
      final history = await ref.read(monbooruHistoryStoreProvider).all();
      return _Basis(
        favorites: [...ref.read(favoritePostStateProvider)],
        sent: [for (final entry in history) entry.post],
        library: await library(),
        liked: feedback.likedPosts(),
      );
    }

    Future<List<Post>> fetch(_Query q) async {
      final settings = ref.read(serverSettingStateProvider);
      final repo = ref.read(imageboardRepoProvider(q.server));
      Future<List<Post>> page(int n) async => (await repo.getPage(
        PageOption(
          query: q.tag,
          limit: settings.postLimit,
          searchRating: settings.searchRating,
          language: settings.searchLanguages[q.server.id] ?? '',
          random: q.random,
          seed: q.seed,
        ),
        n,
      )).toList();
      try {
        var result = await page(q.page);
        // fewer pages than the random start: from the first one
        if (result.isEmpty && q.page > 0) {
          q.page = 0;
          result = await page(0);
        }
        q.page++;
        if (result.isEmpty) q.done = true;
        final blocked = blockedTags(q.server);
        return result.where((it) => !it.allTags.any(blocked.contains)).toList();
      } catch (_) {
        q.done = true;
        return const [];
      }
    }

    _Query query(
      String tag,
      Server server, {
      bool discovered = false,
      bool randomOrder = false,
    }) => _Query(
      tag,
      server,
      // newest first: start on one of the first pages, so a refresh doesn't
      // show the same posts; at random, every page is another draw
      discovered || randomOrder ? 0 : random.nextInt(_startPages),
      discovered: discovered,
      random: randomOrder,
      seed: randomOrder ? 1 + random.nextInt(0x7ffffffe) : 0,
    );

    Future<void> load({bool fresh = false}) async {
      if (loading.value && !fresh) return;
      loading.value = true;
      error.value = false;
      final taste = feedback.taste();
      final boorus = servers.where(_isBooru).toList();
      var known = const <String>{};
      try {
        if (fresh) {
          final sources = await source();
          if (!context.mounted) return;
          final bool Function(Post) counts;
          if (all) {
            counts = (it) => !isNhentaiPost(it);
          } else if (NhentaiJsonParser.isNhentai(server)) {
            counts = isNhentaiPost;
          } else {
            // the Monbooru library goes with every booru
            bool same(Post it) =>
                it.serverId == server.id || isMonbooruPost(it);
            counts = sources.all.where(same).length >= _minSameServer
                ? same
                : (it) => !isNhentaiPost(it);
          }
          basis.value = sources.where(counts);
          owned.value = {
            for (final post in [...sources.sent, ...sources.library])
              if (post.fileMd5.isNotEmpty) post.fileMd5,
          };
          final liked = basis.value.all;
          known = {for (final post in liked) ...ForYou.tagsOf(post)};
          final interests = ForYou.interests(
            liked,
            blocked: blockedTags(server),
            taste: taste,
          );
          noInterests.value = interests.isEmpty;
          final tags = ForYou.pick(
            interests,
            count: all ? 6 : 4,
            avoid: lastPicked.value,
            random: random,
          );
          lastPicked.value = tags.toSet();
          posts.value = const [];
          // mixed: every other tag at random (the tags come in random order)
          queries.value = [
            for (final (i, tag) in tags.indexed)
              if (all ? boorus.isNotEmpty : server != Server.empty)
                query(
                  tag,
                  all ? boorus[random.nextInt(boorus.length)] : server,
                  randomOrder: switch (order.value) {
                    ForYouOrder.newest => false,
                    ForYouOrder.random => true,
                    ForYouOrder.mixed => i.isOdd,
                  },
                ),
          ];
        }
        final open = queries.value.where((it) => !it.done).toList();
        if (open.isEmpty) {
          error.value = posts.value.isEmpty && !noInterests.value;
          return;
        }
        final results = [...await Future.wait(open.map(fetch))];
        if (!context.mounted) return;
        if (fresh) {
          // Something new among what the picked tags found is searched as
          // well; with all servers, where its posts came from.
          final found = ForYou.discover(
            results.expand((it) => it),
            known: known,
            exclude: {
              ...blockedTags(server),
              ...taste.less,
              ...taste.never,
              ...taste.more,
              // probably why posts were marked as not interesting
              for (final (tag, _) in ForYou.suspects(
                basis.value.all,
                taste: taste,
              ))
                tag,
              for (final q in queries.value) q.tag,
            },
          );
          final tags = ForYou.pick(
            found,
            count: _discoverCount(queries.value.length),
            top: 10,
            avoid: lastDiscovered.value,
            random: random,
          );
          lastDiscovered.value = tags.toSet();
          Server serverOf(String tag) {
            if (!all) return server;
            for (final post in results.expand((it) => it)) {
              if (!ForYou.tagsOf(post).contains(tag)) continue;
              final found = servers.findById(post.serverId);
              if (found != null) return found;
            }
            return boorus.isEmpty
                ? server
                : boorus[random.nextInt(boorus.length)];
          }

          // newest first, so it shows what's going on with it now, unless
          // only random was asked for
          final discovered = [
            for (final tag in tags)
              query(
                tag,
                serverOf(tag),
                discovered: true,
                randomOrder: order.value == ForYouOrder.random,
              ),
          ];
          if (discovered.isNotEmpty) {
            queries.value = [...queries.value, ...discovered];
            results.addAll(await Future.wait(discovered.map(fetch)));
            if (!context.mounted) return;
          }
        }
        // a different order each time, so the same tag doesn't always lead
        results.shuffle(random);
        // what's in Monbooru already isn't new (unless the feed is of
        // Monbooru)
        bool isOwned(Post post) =>
            owned.value.contains(post.fileMd5) && !isMonbooruPost(post);
        for (final (i, page) in results.indexed) {
          results[i] = [
            for (final post in page)
              if (!isOwned(post)) post,
          ];
        }
        final favorites = {
          for (final post in ref.read(favoritePostStateProvider)) post.viewId,
        };
        final next = ForYou.mix(
          results,
          seen: {
            ...favorites,
            ...feedback.hiddenKeys,
            for (final it in posts.value) it.viewId,
          },
        );
        posts.value = [...posts.value, ...next];
        error.value = posts.value.isEmpty;
      } finally {
        if (context.mounted) loading.value = false;
      }
    }

    void search(_Query q) => context.router.push(
      HomeRoute(
        session: SearchSession(serverId: q.server.id, query: q.tag),
      ),
    );

    // The timeline controller calls the latest load.
    final loadRef = useRef(load);
    loadRef.value = load;

    useEffect(() {
      load(fresh: true);
      return null;
    }, [server.id, chosen]);

    final t = context.t.forYou;
    // Posts marked as not interesting or with a "never" tag are kept, so
    // taking that back shows them again.
    final hidden = feedback.hiddenKeys;
    final never = feedback.tagsWith(ForYouTagChoice.never).toSet();
    final visible = [
      for (final post in posts.value)
        if (!hidden.contains(post.viewId) &&
            (never.isEmpty || !post.allTags.any(never.contains)))
          post,
    ];
    final Widget body;
    if (visible.isEmpty) {
      body = loading.value
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: NoticeCard(
                icon: const Icon(Icons.auto_awesome_outlined),
                margin: const EdgeInsets.all(32),
                children: Text(
                  noInterests.value
                      ? t.noInterests
                      : error.value || posts.value.isNotEmpty
                      ? t.nothingFound
                      : '',
                ),
              ),
            );
    } else {
      body = PostSelectionScope(
        posts: () => visible,
        actions: [
          PostSelectionAction(
            icon: Icons.thumb_down_outlined,
            tooltip: t.notInterested,
            onPressed: (context, selected) => feedback.hide(selected),
          ),
        ],
        child: RefreshIndicator(
          onRefresh: () => load(fresh: true),
          child: CustomScrollView(
            controller: scrollController,
            slivers: [
              SliverSafeArea(
                sliver: SliverPadding(
                  padding: const EdgeInsets.all(10),
                  sliver: Timeline(posts: visible),
                ),
              ),
              if (loading.value)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return ProviderScope(
      overrides: [
        searchSessionProvider.overrideWith((ref) => session),
        forYouRatingProvider.overrideWithValue(true),
        timelineControllerProvider.overrideWith(
          (ref) => TimelineController(
            scrollController: scrollController,
            onLoadMore: () => loadRef.value(),
          ),
        ),
      ],
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            all
                ? '${t.title} · ${t.allServers}'
                : '${t.title} · ${server.name}',
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: t.servers,
              icon: const Icon(Icons.dns_outlined),
              onSelected: (id) =>
                  choice.value = id == session.serverId ? null : id,
              itemBuilder: (context) => [
                CheckedPopupMenuItem(
                  value: allServers,
                  checked: all,
                  child: Text(t.allServers),
                ),
                const PopupMenuDivider(),
                for (final it in servers)
                  CheckedPopupMenuItem(
                    value: it.id,
                    checked: !all && it.id == server.id,
                    child: Text(it.name),
                  ),
              ],
            ),
            PopupMenuButton<ForYouOrder>(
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
                load(fresh: true);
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
            ),
            IconButton(
              tooltip: t.feedback,
              icon: const Icon(Icons.tune),
              onPressed: () => _FeedbackSheet.show(
                context,
                basis: basis.value,
                blocked: blockedTags(server),
              ),
            ),
            IconButton(
              tooltip: t.refresh,
              icon: const Icon(Icons.refresh),
              onPressed: loading.value ? null : () => load(fresh: true),
            ),
          ],
          bottom: queries.value.isEmpty
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final q in queries.value)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _TagChip(
                              query: q,
                              showServer: all,
                              choice: feedback.choiceOf(q.tag),
                              onSearch: () => search(q),
                              onOptions: () => _TagSheet.show(
                                context,
                                query: q,
                                onSearch: () => search(q),
                                onNever: () {
                                  // not searched any further; its posts
                                  // are left out above
                                  q.done = true;
                                  queries.value = [
                                    for (final it in queries.value)
                                      if (it != q) it,
                                  ];
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        body: body,
      ),
    );
  }
}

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
    final label = showServer
        ? '${query.tag} · ${query.server.name}'
        : query.tag;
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
            subtitle: query.discovered ? Text(t.discovered) : null,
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
