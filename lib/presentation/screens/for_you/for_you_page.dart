import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/monbooru_library.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/settings_repo.dart';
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

part 'for_you_sheets.dart';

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
    this.companion,
  });

  final String tag;

  /// A second tag searched together with [tag]; dropped if that finds
  /// nothing.
  String? companion;

  /// What is searched for.
  String get text => companion == null ? tag : '$tag $companion';

  List<String> get tags => [tag, ?companion];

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
/// what they gave a thumbs up. Each refresh picks a few of those tags
/// anew, plus one the feed discovers among their results. The user can ask
/// for more, less or none of a tag and hide posts.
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

  /// How many of the user's tags a refresh searches: more make a more
  /// varied feed.
  /// nhentai turns away quick series of requests, so it gets fewer.
  static int _pickCount(Server server, {required bool all}) => all
      ? 10
      : NhentaiJsonParser.isNhentai(server)
      ? 4
      : 8;

  /// Discovered tags searched besides the picked ones, so they are [share]
  /// of the searches.
  static int _discoverCount(int picked, double share) =>
      share <= 0 ? 0 : max(1, (picked * share / (1 - share)).round());

  /// Searches of a refresh that ask for two tags that go together.
  static const _pairs = 2;

  /// Percent of new posts, unless chosen otherwise, and at most.
  static const _defaultNewShare = 20;
  static const _maxNewShare = 50;

  static int _newShare(SettingsRepo repo) =>
      repo.get(Setting.forYouNewShare, or: _defaultNewShare);

  /// Whether [server] takes two tags separated by a space.
  static bool _takesPairs(Server server) =>
      !NhentaiJsonParser.isNhentai(server) &&
      !server.searchUrl.contains('api/v1/json/search');

  /// With fewer unseen posts in a load, seen ones are shown again.
  static const _minUnseen = 20;

  /// Searches sent at once; the rest wait, so a booru isn't asked too
  /// much at the same time.
  static const _parallel = 5;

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
    // tag weights of the last refresh, to rank the posts by
    final weights = useRef<Map<String, double>>(const {});
    final seen = ref.watch(forYouSeenStoreProvider);
    useEffect(() => seen.flush, [seen]);
    final sources = ref.watch(forYouSourcesStoreProvider);
    useEffect(() => sources.flush, [sources]);
    // the tags each post of the feed was found with
    final origin = useRef<Map<String, List<String>>>({});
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

    Set<String> blockedTags(Server server) =>
        ref.read(tagsBlockerStateProvider).blockedOn(server.id);

    bool isNhentaiPost(Post post) {
      final s = servers.findById(post.serverId);
      return s != null && NhentaiJsonParser.isNhentai(s);
    }

    bool isMonbooruPost(Post post) {
      final s = servers.findById(post.serverId);
      return s != null && MonbooruJsonParser.isMonbooru(s);
    }

    /// What the feed learns from, each source on its own.
    Future<_Basis> source() async {
      final history = await ref.read(monbooruHistoryStoreProvider).all();
      return _Basis(
        favorites: [...ref.read(favoritePostStateProvider)],
        sent: [for (final entry in history) entry.post],
        library: await MonbooruLibrary.sample(
          servers.where(MonbooruJsonParser.isMonbooru).toList(),
          rating: ref.read(serverSettingStateProvider).searchRating,
          random: random,
          fetch: (server, option, page) =>
              ref.read(imageboardRepoProvider(server)).getPage(option, page),
        ),
        liked: feedback.likedPosts(),
      );
    }

    Future<List<Post>> fetch(_Query q) async {
      final settings = ref.read(serverSettingStateProvider);
      final repo = ref.read(imageboardRepoProvider(q.server));
      Future<List<Post>> page(int n) async => (await repo.getPage(
        PageOption(
          query: q.text,
          limit: settings.postLimit,
          searchRating: settings.searchRating,
          language: settings.searchLanguages[q.server.id] ?? '',
          random: q.random,
          seed: q.seed,
        ),
        n,
      )).toList();
      // fewer pages than the random start: from the first one
      Future<List<Post>> search() async {
        var result = await page(q.page);
        if (result.isEmpty && q.page > 0) {
          q.page = 0;
          result = await page(0);
        }
        return result;
      }

      try {
        List<Post> result;
        try {
          result = await search();
        } catch (_) {
          // the booru may not take two tags
          if (q.companion == null) rethrow;
          result = const [];
        }
        // nothing with both: the first tag alone, from now on
        if (result.isEmpty && q.companion != null && posts.value.isEmpty) {
          q.companion = null;
          result = await search();
        }
        q.page++;
        if (result.isEmpty) q.done = true;
        final blocked = blockedTags(q.server);
        return result.where((it) => !it.hasAnyTag(blocked)).toList();
      } catch (_) {
        q.done = true;
        return const [];
      }
    }

    /// Result pages of [list], at most [_parallel] searches at a time.
    Future<List<List<Post>>> fetchAll(List<_Query> list) async => [
      for (var i = 0; i < list.length; i += _parallel)
        ...await Future.wait(list.skip(i).take(_parallel).map(fetch)),
    ];

    _Query query(
      String tag,
      Server server, {
      bool discovered = false,
      bool randomOrder = false,
      String? companion,
    }) => _Query(
      tag,
      server,
      companion: companion,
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
      unawaited(seen.flush());
      final boorus = servers.where(_isBooru).toList();
      var known = const <String>{};
      try {
        if (fresh) {
          final basisNow = await source();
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
            counts = basisNow.all.where(same).length >= _minSameServer
                ? same
                : (it) => !isNhentaiPost(it);
          }
          basis.value = basisNow.where(counts);
          owned.value = {
            for (final post in [...basisNow.sent, ...basisNow.library])
              if (post.fileMd5.isNotEmpty) post.fileMd5,
          };
          final liked = basis.value.all;
          known = {for (final post in liked) ...ForYou.tagsOf(post)};
          final interests = ForYou.interests(
            liked,
            blocked: blockedTags(server),
            taste: taste,
            // what the user liked of what the feed showed
            hits: sources.hits({
              for (final post in [
                ...basisNow.favorites,
                ...basisNow.sent,
                ...basisNow.liked,
              ])
                post.viewId,
            }),
          );
          noInterests.value = interests.isEmpty;
          weights.value = {for (final (tag, weight) in interests) tag: weight};
          final tags = ForYou.pick(
            interests,
            count: _pickCount(server, all: all),
            avoid: lastPicked.value,
            random: random,
          );
          lastPicked.value = tags.toSet();
          posts.value = const [];
          origin.value = {};
          Server serverFor() =>
              all ? boorus[random.nextInt(boorus.length)] : server;
          var pairs = 0;
          // mixed: every other tag at random (the tags come in random order)
          final picked = <_Query>[];
          for (final (i, tag) in tags.indexed) {
            if (all ? boorus.isEmpty : server == Server.empty) break;
            final target = serverFor();
            final companion = pairs < _pairs && _takesPairs(target)
                ? ForYou.companionOf(
                    tag,
                    liked,
                    weights: weights.value,
                    less: taste.less,
                  )
                : null;
            if (companion != null) pairs++;
            picked.add(
              query(
                tag,
                target,
                companion: companion,
                // two tags and a random order are too much for some boorus
                randomOrder:
                    companion == null &&
                    switch (order.value) {
                      ForYouOrder.newest => false,
                      ForYouOrder.random => true,
                      ForYouOrder.mixed => i.isOdd,
                    },
              ),
            );
          }
          queries.value = picked;
        }
        final open = queries.value.where((it) => !it.done).toList();
        if (open.isEmpty) {
          error.value = posts.value.isEmpty && !noInterests.value;
          return;
        }
        final results = await fetchAll(open);
        // the search behind each page of results
        final searched = [...open];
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
              for (final q in queries.value) ...q.tags,
            },
          );
          final count = _discoverCount(
            queries.value.length,
            _newShare(settingsRepo) / 100,
          );
          final tags = ForYou.pick(
            found,
            count: count,
            top: max(10, count * 2),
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
            results.addAll(await fetchAll(discovered));
            searched.addAll(discovered);
            if (!context.mounted) return;
          }
        }
        // what's in Monbooru already isn't new (unless the feed is of
        // Monbooru)
        bool isOwned(Post post) =>
            owned.value.contains(post.fileMd5) && !isMonbooruPost(post);
        final excluded = {
          for (final post in ref.read(favoritePostStateProvider)) post.viewId,
          ...feedback.hiddenKeys,
          for (final it in posts.value) it.viewId,
        };
        final familiar = <List<Post>>[];
        final fresher = <List<Post>>[];
        for (final (i, page) in results.indexed) {
          for (final post in page) {
            origin.value.putIfAbsent(post.viewId, () => searched[i].tags);
          }
          (searched[i].discovered ? fresher : familiar).add([
            for (final post in page)
              if (!isOwned(post) && !excluded.contains(post.viewId)) post,
          ]);
        }
        // a different order each time, so the same tag doesn't always lead
        familiar.shuffle(random);
        fresher.shuffle(random);
        List<Post> ranked(
          List<List<Post>> pages, {
          Set<String> without = const {},
        }) => ForYou.rank(
          pages,
          weights: weights.value,
          less: taste.less,
          seen: without,
        );
        // shown before: only when there is hardly anything else
        final old = {
          for (final page in [...familiar, ...fresher])
            for (final post in page)
              if (seen.contains(post.viewId)) post.viewId,
        };
        final newFamiliar = ranked(familiar, without: old);
        final newFresh = ranked(
          fresher,
          without: {...old, for (final post in newFamiliar) post.viewId},
        );
        var next = ForYou.interleave(
          newFamiliar,
          newFresh,
          share: _newShare(settingsRepo) / 100,
        );
        if (next.length < _minUnseen && old.isNotEmpty) {
          next = [
            ...next,
            ...ranked(
              [...familiar, ...fresher],
              without: {for (final post in next) post.viewId},
            ),
          ];
        }
        posts.value = [...posts.value, ...next];
        error.value = posts.value.isEmpty;
      } finally {
        if (context.mounted) loading.value = false;
      }
    }

    void search(_Query q) => context.router.push(
      HomeRoute(
        session: SearchSession(serverId: q.server.id, query: q.text),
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
        if (!hidden.contains(post.viewId) && !post.hasAnyTag(never)) post,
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
                  sliver: Timeline(
                    posts: visible,
                    onShown: (post) {
                      seen.mark(post.viewId);
                      sources.record(
                        post.viewId,
                        origin.value[post.viewId] ?? const [],
                      );
                    },
                  ),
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
          title: Text('${t.title} · ${all ? t.allServers : server.name}'),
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
              onPressed: () async {
                final before = _newShare(settingsRepo);
                await _FeedbackSheet.show(
                  context,
                  basis: basis.value,
                  blocked: blockedTags(server),
                );
                if (context.mounted && _newShare(settingsRepo) != before) {
                  await loadRef.value(fresh: true);
                }
              },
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
