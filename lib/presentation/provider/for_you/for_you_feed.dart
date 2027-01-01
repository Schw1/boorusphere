import 'dart:async';
import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/booru/post_variants.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/settings_repo.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_searcher.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_state.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_basis_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// In which order the feed asks for each tag's posts: newest first, at
/// random (from all of the tag's posts, old ones too), or some tags one
/// way and some the other. Only for the feed; searches keep their own.
enum ForYouOrder {
  newest,
  random,
  mixed;

  static ForYouOrder of(SettingsRepo repo) =>
      values.asNameMap()[repo.get(Setting.forYouOrder, or: mixed.name)] ??
      mixed;
}

/// What each tag says about the user's taste ([ForYou.affinity]), as of the
/// last feed: why a post is in it.
final forYouAffinityProvider =
    NotifierProvider<ForYouAffinity, Map<String, double>>(ForYouAffinity.new);

class ForYouAffinity extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  void set(Map<String, double> weights) => state = weights;
}

/// The feed of a server (by its id), or of every booru ([ForYouFeed.all]).
/// Each is kept while the app runs, and beyond that as a snapshot.
final forYouFeedProvider =
    NotifierProvider.family<ForYouFeed, FeedState, String>(ForYouFeed.new);

/// Posts for the tags the user is into, taken from their favorites, what
/// they sent to Monbooru, their Monbooru library, their downloads and what
/// they gave a thumbs up. Each refresh picks a few of those tags anew, plus
/// some the feed discovers among their results.
class ForYouFeed extends Notifier<FeedState> {
  ForYouFeed(this.target);

  /// [target] of the feed of every booru.
  static const all = '*';

  final String target;

  bool get _isOfAll => target == all;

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

  /// Searches of a refresh that ask for two tags that go together.
  static const _pairs = 2;

  /// Percent of new posts, unless chosen otherwise, and at most.
  static const _defaultNewShare = 20;
  static const maxNewShare = 50;

  static int newShare(SettingsRepo repo) =>
      repo.get(Setting.forYouNewShare, or: _defaultNewShare);

  /// With fewer unseen posts in a load, the searches go on for up to
  /// [_moreRounds] more pages each ([_moreRoundsOnNhentai]); if that isn't
  /// enough, seen posts fill it up.
  static const _minUnseen = 20;
  static const _moreRounds = 3;
  static const _moreRoundsOnNhentai = 1;

  /// With this many posts of discovered tags held back, their searches wait.
  static const _enoughHeldBack = 40;

  /// Of a feed that is kept: posts before the one the user was at, and
  /// posts at all.
  static const _keptBefore = 60;
  static const _kept = 300;

  final _random = Random();

  /// Posts the searches found but the feed didn't show yet: of discovered
  /// tags, too many for their share, and ones it showed before.
  var _heldBack = <Post>[];
  var _shownBefore = <Post>[];

  /// The tags each post of the feed was found with.
  var _origin = <String, List<String>>{};
  var _affinity = <String, double>{};
  var _lastDiscovered = <String>{};

  /// Counts the loads: a refresh makes one still under way outdated.
  int _lastLoad = 0;
  String _anchor = '';

  @override
  FeedState build() {
    final hasPrevious = _previous() != null;
    final last = ref.read(forYouSnapshotStoreProvider).read(target);
    if (_restore(last) case final restored?) {
      return restored.copyWith(hasPrevious: hasPrevious);
    }
    return FeedState(loading: true, hasPrevious: hasPrevious);
  }

  /// The feed before this one, if it is for the rating chosen now.
  Map<String, dynamic>? _previous() {
    final json = ref
        .read(forYouSnapshotStoreProvider)
        .read(target, previous: true);
    return json?['rating'] == _currentRating ? json : null;
  }

  FeedSearcher get _searcher => ref.read(feedSearcherProvider);

  /// The server of the feed; of [all], null.
  Server? get _server => _isOfAll ? null : _searcher.serverOf(target);

  bool get _isNhentai => NhentaiJsonParser.isNhentai(_server);

  String get _currentRating =>
      ref.read(serverSettingStateProvider).searchRating.name;

  /// The page is opened: goes on with the feed from last time, or loads
  /// one if there is none for the rating chosen now.
  void open() {
    if (state.posts.isEmpty || state.rating != _currentRating) {
      unawaited(refresh());
      return;
    }
    ref.read(forYouAffinityProvider.notifier).set(_affinity);
    // what the user has by now, to leave it out further down
    unawaited(ref.read(forYouBasisProvider.notifier).load());
  }

  /// The page is closed: the feed waits at the post the user was at. What
  /// is far above goes, so it isn't built again just to get there.
  Future<void> close() async {
    // the app itself is being closed
    if (!ref.mounted) return;
    if (state.posts.isNotEmpty) {
      final at = _indexOf(_anchor);
      state = state.copyWith(
        posts: state.posts.sublist(max(0, at - _keptBefore)),
        anchor: _anchor,
        session: state.session + 1,
      );
    }
    await save();
  }

  int _indexOf(String viewId) =>
      max(0, state.posts.indexWhere((it) => it.viewId == viewId));

  /// Remembers the post the user is at, for [close] and [save].
  void stayAt(Post post) => _anchor = post.viewId;

  /// The post was on the screen: it counts as seen, and the feed remembers
  /// how it was found.
  void markShown(Post post) {
    ref.read(forYouSeenStoreProvider).mark(post.viewId, md5: post.fileMd5);
    ref
        .read(forYouSourcesStoreProvider)
        .record(post.viewId, _origin[post.viewId] ?? const []);
  }

  /// Writes the feed and what was learned from it.
  Future<void> save() => Future.wait([
    ref.read(forYouSeenStoreProvider).flush(),
    ref.read(forYouSourcesStoreProvider).flush(),
    if (state.posts.isNotEmpty)
      ref.read(forYouSnapshotStoreProvider).write(target, _snapshot()),
  ]);

  Map<String, dynamic> _snapshot() {
    final start = max(0, _indexOf(_anchor) - _keptBefore);
    final posts = state.posts.skip(start).take(_kept).toList();
    return {
      'rating': state.rating,
      'anchor': _anchor,
      'posts': posts,
      'heldBack': _heldBack.take(_enoughHeldBack).toList(),
      'queries': state.queries,
      'origin': {
        for (final post in [...posts, ..._heldBack.take(_enoughHeldBack)])
          post.viewId: ?_origin[post.viewId],
      },
      'affinity': _affinity,
    };
  }

  /// Takes over a [_snapshot]; null if there is none that can be read.
  FeedState? _restore(Map<String, dynamic>? json) {
    if (json == null) return null;
    try {
      List<Post> posts(String key) => [
        for (final it in json[key] as List)
          Post.fromJson(it as Map<String, dynamic>),
      ];
      final shown = posts('posts');
      final heldBack = posts('heldBack');
      final servers = _searcher.servers;
      final queries = [
        for (final it in json['queries'] as List)
          ?FeedQuery.fromJson(it as Map<String, dynamic>, servers.findById),
      ];
      final origin = {
        for (final MapEntry(:key, :value) in (json['origin'] as Map).entries)
          key as String: (value as List).cast<String>(),
      };
      final affinity = {
        for (final MapEntry(:key, :value) in (json['affinity'] as Map).entries)
          key as String: (value as num).toDouble(),
      };
      _anchor = json['anchor'] as String;
      _heldBack = heldBack;
      _shownBefore = [];
      _origin = origin;
      _affinity = affinity;
      return FeedState(
        posts: shown,
        queries: queries,
        anchor: _anchor,
        rating: json['rating'] as String,
      );
    } catch (e) {
      debugPrint('ForYouFeed._restore: $e');
      return null;
    }
  }

  /// Changes back to the feed before this one; this one can be brought back
  /// the same way.
  Future<void> goBack() async {
    final snapshots = ref.read(forYouSnapshotStoreProvider);
    final previous = _previous();
    final current = state.posts.isEmpty ? null : _snapshot();
    final restored = _restore(previous);
    if (restored == null) {
      await snapshots.write(target, null, previous: true);
      state = state.copyWith(hasPrevious: false);
      return;
    }
    // a load still under way is for the other feed
    _lastLoad++;
    state = restored.copyWith(
      hasPrevious: current != null,
      session: state.session + 1,
    );
    ref.read(forYouAffinityProvider.notifier).set(_affinity);
    await snapshots.write(target, previous);
    await snapshots.write(target, current, previous: true);
  }

  /// Searches that go on: of tags the user never wants to see, none.
  List<FeedQuery> _openQueries(ForYouTaste taste) => [
    for (final it in state.queries)
      if (!it.done && !it.tags.any(taste.never.contains)) it,
  ];

  /// A new feed with other tags. The one until now can be brought back with
  /// [goBack], unless it isn't for the rating chosen now.
  Future<void> refresh() async {
    final keep = state.posts.isNotEmpty && state.rating == _currentRating;
    if (keep) {
      unawaited(
        ref
            .read(forYouSnapshotStoreProvider)
            .write(target, _snapshot(), previous: true),
      );
    }
    await _load(fresh: true, hasPrevious: keep || _previous() != null);
  }

  Future<void> loadMore() async {
    if (state.loading || state.posts.isEmpty) return;
    await _load();
  }

  /// How many of the user's tags and how many discovered ones a refresh
  /// searches, so the discovered ones are about [share] of the searches.
  ({int picked, int discovered}) _searches(double share) {
    if (_isNhentai) {
      final discovered = share <= 0
          ? 0
          : max(1, (_searchesOnNhentai * share).round());
      return (
        picked: min(_pickedOnNhentai, _searchesOnNhentai - discovered),
        discovered: discovered,
      );
    }
    final picked = _isOfAll ? _pickedOnAll : _picked;
    return (
      picked: picked,
      discovered: share <= 0
          ? 0
          : max(1, (picked * share / (1 - share)).round()),
    );
  }

  FeedQuery _query(
    String tag,
    Server server, {
    bool discovered = false,
    bool random = false,
    String? companion,
  }) => FeedQuery(
    tag,
    server,
    companion: companion,
    // newest first: start on one of the first pages, so a refresh doesn't
    // show the same posts
    startPage: discovered ? 0 : _random.nextInt(_startPages),
    discovered: discovered,
    random: random,
    seed: 1 + _random.nextInt(0x7ffffffe),
  );

  Server _anyOf(List<Server> boorus) => boorus[_random.nextInt(boorus.length)];

  /// Searches for the user's tags of this refresh, some of them together
  /// with a second one.
  List<FeedQuery> _pick(
    List<(String, double)> interests,
    List<Post> liked,
    ForYouTaste taste, {
    required int count,
  }) {
    final tags = ForYou.pick(
      interests,
      count: count,
      avoid: {for (final it in state.queries) it.tag},
      random: _random,
    );
    final server = _server;
    final boorus = _searcher.boorus;
    final targets = {
      if (server == null ? boorus.isNotEmpty : server != Server.empty)
        for (final tag in tags) tag: server ?? _anyOf(boorus),
    };
    final pairs = ForYou.pairs(
      [
        for (final MapEntry(key: tag, value: target) in targets.entries)
          if (FeedSearcher.takesPairs(target)) tag,
      ],
      liked,
      weights: {for (final (tag, weight) in interests) tag: weight},
      less: taste.less,
      count: _pairs,
    );
    final order = ForYouOrder.of(ref.read(settingsRepoProvider));
    return [
      // mixed: every other tag at random (the tags come in random order)
      for (final (i, MapEntry(key: tag, value: target))
          in targets.entries.indexed)
        _query(
          tag,
          target,
          companion: pairs[tag],
          random: switch (order) {
            ForYouOrder.newest => false,
            ForYouOrder.random => true,
            ForYouOrder.mixed => i.isOdd,
          },
        ),
    ];
  }

  /// Searches for something new among the posts [found] with the [picked]
  /// tags; with all boorus, where its posts came from.
  List<FeedQuery> _discover(
    List<Post> found,
    List<FeedQuery> picked,
    List<Post> liked,
    ForYouTaste taste, {
    required int count,
  }) {
    final server = _server;
    final candidates = ForYou.discover(
      found,
      known: ForYou.knownTags(liked),
      exclude: {
        ..._searcher.blockedOn(server),
        ...taste.less,
        ...taste.never,
        ...taste.more,
        // probably why posts were marked as not interesting
        for (final (tag, _) in ForYou.suspects(liked, taste: taste)) tag,
        for (final q in picked) ...q.tags,
      },
    );
    final tags = ForYou.pick(
      candidates,
      count: count,
      top: max(10, count * 2),
      avoid: _lastDiscovered,
      random: _random,
    );
    _lastDiscovered = tags.toSet();
    Server? sourceOf(String tag) {
      for (final post in found) {
        if (ForYou.tagsOf(post).contains(tag)) {
          return _searcher.servers.findById(post.serverId);
        }
      }
      return null;
    }

    // newest first, so it shows what's going on with it now, unless only
    // random was asked for
    final random =
        ForYouOrder.of(ref.read(settingsRepoProvider)) == ForYouOrder.random;
    return [
      for (final tag in tags)
        if (server ?? sourceOf(tag) case final target?)
          _query(tag, target, discovered: true, random: random),
    ];
  }

  Future<void> _load({bool fresh = false, bool? hasPrevious}) async {
    final id = ++_lastLoad;
    bool outdated() => !ref.mounted || id != _lastLoad;
    final before = state;
    final taste = ref.read(forYouFeedbackStoreProvider).taste();
    final share = newShare(ref.read(settingsRepoProvider)) / 100;
    final searches = _searches(share);
    state = fresh
        ? FeedState(
            queries: before.queries,
            loading: true,
            hasPrevious: hasPrevious ?? before.hasPrevious,
            rating: _currentRating,
            session: before.session + 1,
          )
        : before.copyWith(loading: true, failed: false);
    unawaited(ref.read(forYouSeenStoreProvider).flush());
    unawaited(ref.read(forYouSourcesStoreProvider).flush());

    var interests = const <(String, double)>[];
    var liked = const <Post>[];
    var likes = 0.0;
    final basisState = ref.read(forYouBasisProvider.notifier);
    try {
      if (fresh) {
        final whole = await basisState.load();
        if (outdated()) return;
        final basis = basisState.of(_server);
        liked = basis.posts;
        final weightOf = basis.weights(DateTime.now());
        likes = ForYou.totalWeight(liked, weightOf: weightOf);
        interests = ForYou.interests(
          liked,
          blocked: _searcher.blockedOn(_server),
          taste: taste,
          // what the user liked of what the feed showed
          hits: ref.read(forYouSourcesStoreProvider).hits(whole.chosenKeys),
          weightOf: weightOf,
        );
        final queries = _pick(interests, liked, taste, count: searches.picked);
        _anchor = '';
        _origin = {};
        _affinity = {};
        _heldBack = [];
        _shownBefore = [];
        state = state.copyWith(
          queries: queries,
          noInterests: interests.isEmpty,
        );
      }

      final isWanted = _wanted(taste);
      final seen = ref.read(forYouSeenStoreProvider);
      bool isSeen(Post post) => seen.contains(post.viewId, md5: post.fileMd5);

      final familiar = <List<Post>>[];
      final fresher = [_heldBack.where(isWanted).toList()];
      final seenBefore = [_shownBefore.where(isWanted).toList()];
      List<Post> ranked(
        List<List<Post>> pages, {
        Iterable<Post> without = const [],
      }) => ForYou.rank(
        pages,
        weights: _affinity,
        less: taste.less,
        seen: {for (final post in without) post.viewId},
      );

      var next = <Post>[];
      var heldBack = <Post>[];
      final rounds = 1 + (_isNhentai ? _moreRoundsOnNhentai : _moreRounds);
      for (var round = 0; round < rounds; round++) {
        var open = _openQueries(taste);
        // enough of the discovered tags is waiting already
        if (fresher.fold(0, (n, it) => n + it.length) >= _enoughHeldBack &&
            open.any((it) => !it.discovered)) {
          open = open.where((it) => !it.discovered).toList();
        }
        if (open.isEmpty) break;
        final results = await _searcher.nextOfAll(open, outdated: outdated);
        if (outdated()) return;
        if (fresh && round == 0) {
          final discovered = _discover(
            [for (final (_, page) in results) ...page],
            state.queries,
            liked,
            taste,
            count: searches.discovered,
          );
          state = state.copyWith(queries: [...state.queries, ...discovered]);
          results.addAll(
            await _searcher.nextOfAll(discovered, outdated: outdated),
          );
          if (outdated()) return;
          _affinity = ForYou.affinity(
            interests,
            total: likes,
            pages: [for (final (q, page) in results) (q.tags, page)],
          );
          ref.read(forYouAffinityProvider.notifier).set(_affinity);
        }
        // a different order each time, so the same tag doesn't always lead
        for (final (q, page) in results..shuffle(_random)) {
          for (final post in page) {
            _origin.putIfAbsent(post.viewId, () => q.tags);
          }
          final wanted = page.where(isWanted).toList();
          (q.discovered ? fresher : familiar).add([
            for (final post in wanted)
              if (!isSeen(post)) post,
          ]);
          seenBefore.add(wanted.where(isSeen).toList());
        }
        final rankedFamiliar = ranked(familiar);
        final mixed = ForYou.interleave(
          rankedFamiliar,
          ranked(fresher, without: rankedFamiliar),
          share: share,
        );
        next = mixed.posts;
        heldBack = mixed.rest;
        if (PostVariants.collapse(next).length >= _minUnseen) break;
      }

      // hardly anything new is left: what was held back, then posts shown
      // before
      if (next.length < _minUnseen) {
        final rest = ranked([heldBack]);
        final fill = rest.take(_minUnseen - next.length).toList();
        next = [...next, ...fill];
        heldBack = rest.skip(fill.length).toList();
      }
      var again = ranked(seenBefore, without: next);
      if (next.length < _minUnseen) {
        final fill = again.take(_minUnseen - next.length).toList();
        next = [...next, ...fill];
        again = again.skip(fill.length).toList();
      }
      _heldBack = heldBack;
      _shownBefore = again;
      final posts = _withoutCopies([...state.posts, ...next]);
      state = state.copyWith(
        posts: posts,
        loading: false,
        failed: posts.isEmpty && !state.noInterests,
      );
      unawaited(save());
    } finally {
      if (!outdated() && state.loading) state = state.copyWith(loading: false);
    }
  }

  /// Whether a post may be shown: not a favorite, download or thumbs down
  /// already, none of the tags the user never wants, and not in Monbooru,
  /// unless the feed is of Monbooru.
  bool Function(Post post) _wanted(ForYouTaste taste) {
    final basis = ref.read(forYouBasisProvider);
    final gone = {
      for (final post in ref.read(favoritePostStateProvider)) post.viewId,
      for (final it in basis.downloads) it.post.viewId,
      ...ref.read(forYouFeedbackStoreProvider).hiddenKeys,
      for (final it in state.posts) it.viewId,
    };
    final owned = {
      for (final post in basis.inMonbooru)
        if (post.fileMd5.isNotEmpty) post.fileMd5,
    };
    return (post) =>
        !gone.contains(post.viewId) &&
        !post.hasAnyTag(taste.never) &&
        (_searcher.isMonbooruPost(post) || !owned.contains(post.fileMd5));
  }

  /// [posts] with each picture once, also if several boorus have it.
  static List<Post> _withoutCopies(List<Post> posts) {
    final known = <String>{};
    return [
      for (final post in posts)
        if (post.fileMd5.isEmpty || known.add(post.fileMd5)) post,
    ];
  }
}
