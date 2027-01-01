import 'dart:async';
import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_basis.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_searcher.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_basis_state.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// What the artists' part of the "For you" page shows.
class ArtistFeedState {
  const ArtistFeedState({
    this.artists = const [],
    this.posts = const [],
    this.newKeys = const {},
    this.withNew = const {},
    this.unseen = 0,
    this.loading = false,
    this.checked = false,
  });

  /// Those with new posts first.
  final List<FeedArtist> artists;

  /// Posts since the last visit first, then the older ones.
  final List<Post> posts;

  /// `Post.viewId` of the posts since the last visit.
  final Set<String> newKeys;

  /// Names of the artists these are by.
  final Set<String> withNew;

  /// How many of them the user hasn't looked at yet, for a badge.
  final int unseen;
  final bool loading;

  /// The artists were asked for at least once.
  final bool checked;

  ArtistFeedState copyWith({
    List<FeedArtist>? artists,
    List<Post>? posts,
    Set<String>? newKeys,
    Set<String>? withNew,
    int? unseen,
    bool? loading,
    bool? checked,
  }) => ArtistFeedState(
    artists: artists ?? this.artists,
    posts: posts ?? this.posts,
    newKeys: newKeys ?? this.newKeys,
    withNew: withNew ?? this.withNew,
    unseen: unseen ?? this.unseen,
    loading: loading ?? this.loading,
    checked: checked ?? this.checked,
  );
}

/// New posts of the user's artists on a server (by its id), or on every
/// booru ([ForYouFeed.all]).
final artistFeedProvider =
    NotifierProvider.family<ArtistFeed, ArtistFeedState, String>(
      ArtistFeed.new,
    );

/// Asks for the newest posts of each artist the user follows or likes, and
/// tells which ones are new since they last looked.
class ArtistFeed extends Notifier<ArtistFeedState> {
  ArtistFeed(this.target);

  final String target;

  /// Artists aren't asked for again within this time, unless the user
  /// wants to or chose other ones.
  static const interval = Duration(minutes: 30);

  /// The same if none of them could be found.
  static const _retry = Duration(minutes: 5);

  /// Posts asked for of each artist at a time.
  static const _pageSize = 20;

  /// nhentai turns away quick series of requests.
  static const _maxOnNhentai = 5;

  var _queries = <FeedQuery>[];
  DateTime? _checkedAt;
  var _rating = '';
  int _lastLoad = 0;

  /// The newest post of each artist found, by server.
  final _newest = <String, Map<String, int>>{};

  @override
  ArtistFeedState build() {
    final store = ref.read(forYouArtistsStoreProvider);
    // other artists: the next [check] asks for them
    void outdate() => _checkedAt = null;
    store.changes.addListener(outdate);
    ref.onDispose(() => store.changes.removeListener(outdate));
    return const ArtistFeedState();
  }

  FeedSearcher get _searcher => ref.read(feedSearcherProvider);

  Server? get _server =>
      target == ForYouFeed.all ? null : _searcher.serverOf(target);

  /// Looks for new posts, if it wasn't done lately or the user [wants].
  Future<void> check({bool wants = false}) async {
    final rating = ref.read(serverSettingStateProvider).searchRating.name;
    final last = _checkedAt;
    if (!wants &&
        rating == _rating &&
        last != null &&
        DateTime.now().difference(last) < interval) {
      return;
    }
    _checkedAt = DateTime.now();
    _rating = rating;
    final id = ++_lastLoad;
    bool outdated() => !ref.mounted || id != _lastLoad;
    state = state.copyWith(loading: true);
    try {
      await ref.read(forYouBasisProvider.notifier).load();
      if (outdated()) return;
      final basis = ref.read(forYouBasisProvider.notifier).of(_server);
      final taste = ref.read(forYouFeedbackStoreProvider).taste();
      var artists = ref
          .read(forYouArtistsStoreProvider)
          .pick(
            basis.posts,
            weightOf: basis.weights(DateTime.now()),
            exclude: {
              ..._searcher.blockedOn(_server),
              ...taste.less,
              ...taste.never,
            },
          );
      if (NhentaiJsonParser.isNhentai(_server)) {
        artists = artists.take(_maxOnNhentai).toList();
      }
      _queries = [
        for (final it in artists)
          if (_serverFor(it.name, basis) case final server?)
            FeedQuery(it.name, server),
      ];
      final pages = await _next(outdated);
      if (outdated()) return;
      final newOf = await _compare(pages);
      if (outdated()) return;
      final posts = _merge(pages);
      final newKeys = {for (final it in newOf.values) ...it};
      state = ArtistFeedState(
        artists: [
          ...artists.where((it) => newOf.containsKey(it.name)),
          ...artists.where((it) => !newOf.containsKey(it.name)),
        ],
        posts: [
          ...posts.where((it) => newKeys.contains(it.viewId)),
          ...posts.where((it) => !newKeys.contains(it.viewId)),
        ],
        newKeys: newKeys,
        withNew: newOf.keys.toSet(),
        unseen: newKeys.length,
        checked: true,
      );
      if (artists.isNotEmpty && posts.isEmpty) {
        _checkedAt = DateTime.now().subtract(interval - _retry);
      }
    } finally {
      if (!outdated() && state.loading) state = state.copyWith(loading: false);
    }
  }

  Future<void> loadMore() async {
    if (state.loading || state.posts.isEmpty) return;
    final id = ++_lastLoad;
    bool outdated() => !ref.mounted || id != _lastLoad;
    state = state.copyWith(loading: true);
    final pages = await _next(outdated);
    if (outdated()) return;
    final known = {for (final it in state.posts) it.viewId};
    state = state.copyWith(
      posts: [
        ...state.posts,
        ..._merge(pages).where((it) => !known.contains(it.viewId)),
      ],
      loading: false,
    );
  }

  /// The user looked at the new posts: the next ones are new from here on.
  Future<void> markVisited() async {
    if (!state.checked) return;
    if (state.unseen > 0) state = state.copyWith(unseen: 0);
    final store = ref.read(forYouArtistsStoreProvider);
    for (final MapEntry(:key, :value) in _newest.entries) {
      await store.markSeen(key, value);
    }
  }

  /// Where to look for [artist]: on the chosen server, or with all boorus
  /// where most of the user's posts of them are from.
  Server? _serverFor(String artist, ForYouBasis basis) {
    final server = _server;
    if (server != null) return server == Server.empty ? null : server;
    final boorus = _searcher.boorus;
    final counts = <String, int>{};
    for (final post in basis.posts) {
      if (boorus.findById(post.serverId) != null &&
          ForYouArtists.artistsOf(post).contains(artist)) {
        counts[post.serverId] = (counts[post.serverId] ?? 0) + 1;
      }
    }
    final most = counts.values.fold(0, max);
    for (final booru in boorus) {
      if (most == 0 || counts[booru.id] == most) return booru;
    }
    return null;
  }

  Future<List<(FeedQuery, List<Post>)>> _next(bool Function() outdated) async {
    final feedback = ref.read(forYouFeedbackStoreProvider);
    final never = feedback.taste().never;
    final hidden = feedback.hiddenKeys;
    final pages = await _searcher.nextOfAll(
      _queries.where((it) => !it.done).toList(),
      outdated: outdated,
      limit: _pageSize,
    );
    return [
      for (final (q, page) in pages)
        (
          q,
          [
            for (final post in page)
              if (!hidden.contains(post.viewId) && !post.hasAnyTag(never)) post,
          ],
        ),
    ];
  }

  /// Keys of the posts in [pages] the user hasn't seen, by artist. Of one
  /// that is asked for the first time, none: the next ones are new.
  Future<Map<String, Set<String>>> _compare(
    List<(FeedQuery, List<Post>)> pages,
  ) async {
    final store = ref.read(forYouArtistsStoreProvider);
    _newest.clear();
    final newOf = <String, Set<String>>{};
    final first = <String, Map<String, int>>{};
    for (final (q, page) in pages) {
      final newest = page.fold(-1, (id, post) => max(id, post.id));
      final seen = store.seenUpTo(q.server.id, q.tag);
      (_newest[q.server.id] ??= {})[q.tag] = newest;
      if (seen == null) {
        (first[q.server.id] ??= {})[q.tag] = newest;
        continue;
      }
      final newKeys = {
        for (final post in page)
          if (post.id > seen) post.viewId,
      };
      if (newKeys.isNotEmpty) newOf[q.tag] = newKeys;
    }
    for (final MapEntry(:key, :value) in first.entries) {
      await store.markSeen(key, value);
    }
    return newOf;
  }

  /// One list of [pages], newest first. Ids of different boorus can't be
  /// compared: with several, the artists take turns.
  static List<Post> _merge(List<(FeedQuery, List<Post>)> pages) {
    final lists = [for (final (_, page) in pages) page];
    final all = <String, Post>{};
    final longest = lists.fold(0, (n, it) => max(n, it.length));
    for (var i = 0; i < longest; i++) {
      for (final list in lists) {
        if (i < list.length) all.putIfAbsent(list[i].viewId, () => list[i]);
      }
    }
    final merged = all.values.toList();
    final ofOneServer = {for (final it in merged) it.serverId}.length <= 1;
    return ofOneServer
        ? (merged..sort((a, b) => b.id.compareTo(a.id)))
        : merged;
  }
}
