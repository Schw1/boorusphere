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
    this.server, {
    required this.startPage,
    required this.seed,
    this.discovered = false,
    this.companion,
    bool random = false,
  }) : _random = random {
    page = this.random ? 0 : startPage;
  }

  final String tag;

  /// A second tag searched together with [tag], until [dropCompanion].
  String? companion;

  /// What is searched for.
  String get text => companion == null ? tag : '$tag $companion';

  List<String> get tags => [tag, ?companion];

  final Server server;
  final bool discovered;

  /// Two tags and a random order are too much for some boorus: with a
  /// [companion], the newest posts are asked for.
  bool get random => _random && companion == null;
  final bool _random;
  final int seed;

  /// The page a search for the newest posts starts at; at random, every
  /// page is another draw.
  final int startPage;
  late int page;
  bool done = false;

  /// Whether it brought any posts yet.
  bool found = false;

  /// Goes on with [tag] alone, from the start.
  void dropCompanion() {
    companion = null;
    page = random ? 0 : startPage;
  }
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
  static const _picked = 8;
  static const _pickedOnAll = 10;

  /// nhentai turns away quick series of requests, so it gets fewer: this
  /// many of the user's tags, and this many searches with discovered ones.
  static const _pickedOnNhentai = 4;
  static const _searchesOnNhentai = 5;

  /// How many of the user's tags and how many discovered ones a refresh
  /// searches, so the discovered ones are about [share] of the searches.
  static ({int picked, int discovered}) _searches(
    Server server, {
    required bool all,
    required double share,
  }) {
    if (!all && NhentaiJsonParser.isNhentai(server)) {
      final discovered = share <= 0
          ? 0
          : max(1, (_searchesOnNhentai * share).round());
      return (
        picked: min(_pickedOnNhentai, _searchesOnNhentai - discovered),
        discovered: discovered,
      );
    }
    final picked = all ? _pickedOnAll : _picked;
    return (
      picked: picked,
      discovered: share <= 0
          ? 0
          : max(1, (picked * share / (1 - share)).round()),
    );
  }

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

  /// With fewer unseen posts in a load, the searches go on for up to
  /// [_moreRounds] more pages each ([_moreRoundsOnNhentai]); if that isn't
  /// enough, seen posts fill it up.
  static const _minUnseen = 20;
  static const _moreRounds = 3;
  static const _moreRoundsOnNhentai = 1;

  /// With this many posts of discovered tags held back, their searches wait.
  static const _enoughHeldBack = 40;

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
    // what each tag says about the user's taste, as of the last refresh, to
    // rank the posts by
    final affinity = useRef<Map<String, double>>(const {});
    // posts the searches found but the feed didn't show yet: of discovered
    // tags, too many for their share, and ones it showed before
    final heldBack = useRef<List<Post>>(const []);
    final shownBefore = useRef<List<Post>>(const []);
    // counts the loads: a refresh makes one still under way outdated
    final lastLoad = useRef(0);
    final seen = ref.watch(forYouSeenStoreProvider);
    useEffect(() => seen.flush, [seen]);
    final sources = ref.watch(forYouSourcesStoreProvider);
    useEffect(() => sources.flush, [sources]);
    // the app may be closed from the background without another word
    useOnAppLifecycleStateChange((_, current) {
      if (current == AppLifecycleState.resumed) return;
      unawaited(seen.flush());
      unawaited(sources.flush());
    });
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
        if (result.isEmpty && q.page > 0 && !q.found) {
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
          if (q.companion == null || q.found) rethrow;
          result = const [];
        }
        // nothing with both: the first tag alone, from now on
        if (result.isEmpty && q.companion != null && !q.found) {
          q.dropCompanion();
          result = await search();
        }
        if (result.isNotEmpty) q.found = true;
        q.page++;
        if (result.isEmpty) q.done = true;
        final blocked = blockedTags(q.server);
        return result.where((it) => !it.hasAnyTag(blocked)).toList();
      } catch (_) {
        q.done = true;
        return const [];
      }
    }

    /// Result pages of [list], each with its search, at most [_parallel]
    /// searches at a time; no further ones once [outdated].
    Future<List<(_Query, List<Post>)>> fetchAll(
      List<_Query> list,
      bool Function() outdated,
    ) async => [
      for (var i = 0; i < list.length && !outdated(); i += _parallel)
        ...await Future.wait(
          list.skip(i).take(_parallel).map((q) async => (q, await fetch(q))),
        ),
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
      // show the same posts
      startPage: discovered ? 0 : random.nextInt(_startPages),
      discovered: discovered,
      random: randomOrder,
      seed: 1 + random.nextInt(0x7ffffffe),
    );

    Future<void> load({bool fresh = false}) async {
      if (loading.value && !fresh) return;
      final id = ++lastLoad.value;
      bool outdated() => !context.mounted || id != lastLoad.value;
      loading.value = true;
      error.value = false;
      unawaited(seen.flush());
      unawaited(sources.flush());
      final taste = feedback.taste();
      final boorus = servers.where(_isBooru).toList();
      final share = _newShare(settingsRepo) / 100;
      final searches = _searches(server, all: all, share: share);
      var interests = const <(String, double)>[];
      try {
        if (fresh) {
          final basisNow = await source();
          if (outdated()) return;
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
          interests = ForYou.interests(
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
          final tags = ForYou.pick(
            interests,
            count: searches.picked,
            avoid: lastPicked.value,
            random: random,
          );
          lastPicked.value = tags.toSet();
          posts.value = const [];
          origin.value = {};
          affinity.value = const {};
          heldBack.value = const [];
          shownBefore.value = const [];
          final targets = {
            if (all ? boorus.isNotEmpty : server != Server.empty)
              for (final tag in tags)
                tag: all ? boorus[random.nextInt(boorus.length)] : server,
          };
          final pairs = ForYou.pairs(
            [
              for (final MapEntry(key: tag, value: target) in targets.entries)
                if (_takesPairs(target)) tag,
            ],
            liked,
            weights: {for (final (tag, weight) in interests) tag: weight},
            less: taste.less,
            count: _pairs,
          );
          // mixed: every other tag at random (the tags come in random order)
          queries.value = [
            for (final (i, MapEntry(key: tag, value: target))
                in targets.entries.indexed)
              query(
                tag,
                target,
                companion: pairs[tag],
                randomOrder: switch (order.value) {
                  ForYouOrder.newest => false,
                  ForYouOrder.random => true,
                  ForYouOrder.mixed => i.isOdd,
                },
              ),
          ];
        }

        /// Searches something new among what the picked tags found as well;
        /// with all servers, where its posts came from.
        Future<List<(_Query, List<Post>)>> discover(List<Post> found) async {
          final candidates = ForYou.discover(
            found,
            known: ForYou.knownTags(basis.value.all),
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
          final count = searches.discovered;
          final tags = ForYou.pick(
            candidates,
            count: count,
            top: max(10, count * 2),
            avoid: lastDiscovered.value,
            random: random,
          );
          lastDiscovered.value = tags.toSet();
          Server serverOf(String tag) {
            if (!all) return server;
            for (final post in found) {
              if (!ForYou.tagsOf(post).contains(tag)) continue;
              final from = servers.findById(post.serverId);
              if (from != null) return from;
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
          if (discovered.isEmpty) return const [];
          queries.value = [...queries.value, ...discovered];
          return fetchAll(discovered, outdated);
        }

        final never = taste.never;
        final gone = {
          for (final post in ref.read(favoritePostStateProvider)) post.viewId,
          ...feedback.hiddenKeys,
          for (final it in posts.value) it.viewId,
        };
        // what's in Monbooru already isn't new (unless the feed is of
        // Monbooru)
        bool isWanted(Post post) =>
            !gone.contains(post.viewId) &&
            !post.hasAnyTag(never) &&
            (isMonbooruPost(post) || !owned.value.contains(post.fileMd5));
        bool isSeen(Post post) => seen.contains(post.viewId, md5: post.fileMd5);

        final familiar = <List<Post>>[];
        final fresher = [heldBack.value.where(isWanted).toList()];
        final before = [shownBefore.value.where(isWanted).toList()];
        List<Post> ranked(
          List<List<Post>> pages, {
          Iterable<Post> without = const [],
        }) => ForYou.rank(
          pages,
          weights: affinity.value,
          less: taste.less,
          seen: {for (final post in without) post.viewId},
        );

        var next = <Post>[];
        final rounds =
            1 +
            (!all && NhentaiJsonParser.isNhentai(server)
                ? _moreRoundsOnNhentai
                : _moreRounds);
        for (var round = 0; round < rounds; round++) {
          var open = queries.value.where((it) => !it.done).toList();
          // enough of the discovered tags is waiting already
          if (fresher.fold(0, (n, it) => n + it.length) >= _enoughHeldBack &&
              open.any((it) => !it.discovered)) {
            open = open.where((it) => !it.discovered).toList();
          }
          if (open.isEmpty) break;
          final results = await fetchAll(open, outdated);
          if (outdated()) return;
          if (fresh && round == 0) {
            results.addAll(
              await discover([for (final (_, page) in results) ...page]),
            );
            if (outdated()) return;
            affinity.value = ForYou.affinity(
              interests,
              total: {for (final it in basis.value.all) it.viewId}.length,
              pages: [for (final (q, page) in results) (q.tags, page)],
            );
          }
          // a different order each time, so the same tag doesn't always lead
          for (final (q, page) in results..shuffle(random)) {
            for (final post in page) {
              origin.value.putIfAbsent(post.viewId, () => q.tags);
            }
            final wanted = page.where(isWanted).toList();
            (q.discovered ? fresher : familiar).add([
              for (final post in wanted)
                if (!isSeen(post)) post,
            ]);
            before.add(wanted.where(isSeen).toList());
          }
          final rankedFamiliar = ranked(familiar);
          final mixed = ForYou.interleave(
            rankedFamiliar,
            ranked(fresher, without: rankedFamiliar),
            share: share,
          );
          next = mixed.posts;
          heldBack.value = mixed.rest;
          if (next.length >= _minUnseen) break;
        }
        // hardly anything new is left: what was held back, then posts shown
        // before
        if (next.length < _minUnseen) {
          final rest = ranked([heldBack.value.where(isWanted).toList()]);
          final fill = rest.take(_minUnseen - next.length).toList();
          next = [...next, ...fill];
          heldBack.value = rest.skip(fill.length).toList();
        }
        var again = ranked(before, without: next);
        if (next.length < _minUnseen) {
          final fill = again.take(_minUnseen - next.length).toList();
          next = [...next, ...fill];
          again = again.skip(fill.length).toList();
        }
        shownBefore.value = again;
        posts.value = [...posts.value, ...next];
        error.value = posts.value.isEmpty && !noInterests.value;
      } finally {
        if (!outdated()) loading.value = false;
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
                      seen.mark(post.viewId, md5: post.fileMd5);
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
