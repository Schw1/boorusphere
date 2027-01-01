import 'dart:async';
import 'dart:math' show Random;

import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/booru/entity/fetch_result.dart';
import 'package:boorusphere/presentation/provider/booru/entity/page_data.dart';
import 'package:boorusphere/presentation/provider/saved_searches.dart';
import 'package:boorusphere/presentation/provider/search_history_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/utils/extensions/string.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'page_state.g.dart';

@riverpod
class PageState extends _$PageState {
  PageState({this.session = const SearchSession()});

  final SearchSession session;
  final _posts = <Post>[];
  final _filteredPosts = <Post>[];
  int _page = 0;

  /// Counts the loads. A load that isn't the latest anymore (e.g. the list
  /// was refreshed while the next page was on its way) drops its result.
  int _run = 0;

  /// Pages without anything to show that are skipped in one go.
  static const maxSkippedPages = 4;

  final _random = Random();

  @override
  FetchResult<PageData> build() {
    _page = 0;
    _posts.clear();
    _filteredPosts.clear();
    ref.listen(tagsBlockerStateProvider, (prev, next) {
      refreshBlockedTags();
    });
    return const FetchResult.idle(PageData());
  }

  Server get _server {
    return ref.read(serverStateProvider).getById(session.serverId);
  }

  Set<String> get blockedTags =>
      ref.read(tagsBlockerStateProvider).blockedOn(_server.id);

  void refreshBlockedTags() {
    final blocked = blockedTags;
    _filteredPosts
      ..clear()
      ..addAll(_posts.where((it) => !it.hasAnyTag(blocked)));

    // A running load shows the lists when it is done.
    if (state is IdleFetchResult || state is LoadingFetchResult) return;

    state = state.copyWith(
      data: state.data.copyWith(
        posts: _posts,
        filteredPosts: List.of(_filteredPosts),
      ),
    );
  }

  Future<void> update(PageOption Function(PageOption) updater) async {
    final newOption = updater(state.data.option);
    state = state.copyWith(data: state.data.copyWith(option: newOption));
    await load();
  }

  Future<void> load() async {
    if (_server == Server.empty) return;
    final run = ++_run;
    final query = state.data.option.query;
    // Collected once per load; the getter walks the whole block list.
    final blocked = blockedTags;
    if (query.toWordList().any(blocked.contains)) {
      state = FetchResult.error(state.data, error: BooruError.tagsBlocked);
      return;
    }

    if (query.isNotEmpty) {
      await ref.read(searchHistoryStateProvider.notifier).save(query, _server);
      // Riverpod 3: using ref/state after the provider was disposed throws.
      if (!ref.mounted || run != _run) return;
    }

    final settings = ref.read(serverSettingStateProvider);
    final current = state.data.option;
    final option = current.copyWith(
      limit: settings.postLimit,
      searchRating: settings.searchRating,
      random: settings.searchRandom,
      sort: settings.searchSorts[_server.id] ?? '',
      language: settings.searchLanguages[_server.id] ?? '',
      // new seed for every new search, kept while loading more pages
      seed: current.clear || current.seed == 0
          ? 1 + _random.nextInt(0x7ffffffe)
          : current.seed,
    );

    if (option.clear) {
      _page = 0;
      _posts.clear();
      _filteredPosts.clear();
    }

    state = FetchResult.loading(
      state.data.copyWith(
        posts: _posts,
        filteredPosts: _filteredPosts,
        option: option,
      ),
    );

    try {
      final repo = ref.read(imageboardRepoProvider(_server));
      final firstPage = _page == 0;
      final knownIds = {for (final post in _posts) post.id};
      for (var skipped = 0; skipped < maxSkippedPages; skipped++) {
        final res = await repo.getPage(option, _page);
        if (!ref.mounted || run != _run) return;
        if (res.isEmpty) {
          state = FetchResult.error(state.data, error: BooruError.empty);
          return;
        }
        _page++;

        final posts = res.where((it) => knownIds.add(it.id)).toList();
        final displayedPosts = posts
            .where((it) => !it.hasAnyTag(blocked))
            .toList();
        // Also the hidden ones, so they show up when a tag is unblocked.
        _posts.addAll(posts);
        if (displayedPosts.isNotEmpty) {
          _filteredPosts.addAll(displayedPosts);
          state = FetchResult.data(
            state.data.copyWith(posts: _posts, filteredPosts: _filteredPosts),
          );
          if (firstPage) _markSeen(option, res);
          return;
        }
      }
      state = FetchResult.error(state.data, error: BooruError.nothingNew);
    } catch (err, stack) {
      if (!ref.mounted || run != _run) return;
      state = FetchResult.error(state.data, error: err, stackTrace: stack);
    }
  }

  /// Opening a saved search shows its new posts, so they count as seen.
  void _markSeen(PageOption option, Iterable<Post> posts) {
    final newestFirst = !option.random && option.sort.isEmpty;
    unawaited(
      ref
          .read(savedSearchesProvider.notifier)
          .markSeen(
            _server.id,
            option.query,
            newestFirst ? posts.map((it) => it.id) : const [],
          ),
    );
  }

  Future<void> loadMore() async {
    if (state is! DataFetchResult) return;

    await _loadNext();
  }

  /// Tries again after an error. After [BooruError.nothingNew] it goes on
  /// with the pages behind the skipped ones, also for a new search.
  Future<void> retry() => switch (state) {
    ErrorFetchResult(error: BooruError.nothingNew) => _loadNext(),
    _ => load(),
  };

  Future<void> _loadNext() => update((it) => it.copyWith(clear: false));
}
