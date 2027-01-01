import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_query.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final feedSearcherProvider = Provider<FeedSearcher>(FeedSearcher.new);

/// Runs the searches of the feeds ("For you", artists, "More like this")
/// with the user's search settings, and leaves out blocked posts.
class FeedSearcher {
  const FeedSearcher(this._ref);

  final Ref _ref;

  /// Searches sent at once; the rest wait, so a booru isn't asked too
  /// much at the same time.
  static const parallel = 5;

  Iterable<Server> get servers => _ref.read(serverStateProvider);

  Server serverOf(String id) => servers.findById(id) ?? Server.empty;

  /// Boorus to search all at once: not nhentai (other tags) and not
  /// Monbooru (what's there is already saved).
  List<Server> get boorus => [
    for (final it in servers)
      if (!NhentaiJsonParser.isNhentai(it) &&
          !MonbooruJsonParser.isMonbooru(it))
        it,
  ];

  bool isNhentaiPost(Post post) =>
      NhentaiJsonParser.isNhentai(servers.findById(post.serverId));

  bool isMonbooruPost(Post post) {
    final server = servers.findById(post.serverId);
    return server != null && MonbooruJsonParser.isMonbooru(server);
  }

  /// Tags blocked on [server]; of every booru (null), only those blocked
  /// everywhere.
  Set<String> blockedOn(Server? server) =>
      _ref.read(tagsBlockerStateProvider).blockedOn(server?.id ?? '');

  /// Whether [server] takes two tags separated by a space.
  static bool takesPairs(Server server) =>
      !NhentaiJsonParser.isNhentai(server) &&
      !server.searchUrl.contains('api/v1/json/search');

  /// The next page of [q] with at most [limit] posts (the user's setting if
  /// null). A search that fails or finds nothing more is done.
  Future<List<Post>> next(FeedQuery q, {int? limit}) async {
    final settings = _ref.read(serverSettingStateProvider);
    final repo = _ref.read(imageboardRepoProvider(q.server));
    Future<List<Post>> page(int n) async => (await repo.getPage(
      PageOption(
        query: q.text,
        limit: limit ?? settings.postLimit,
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
      final blocked = blockedOn(q.server);
      return result.where((it) => !it.hasAnyTag(blocked)).toList();
    } catch (_) {
      q.done = true;
      return const [];
    }
  }

  /// The next page of each of [queries], [parallel] searches at a time; no
  /// further ones once [outdated].
  Future<List<(FeedQuery, List<Post>)>> nextOfAll(
    List<FeedQuery> queries, {
    required bool Function() outdated,
    int? limit,
  }) async => [
    for (var i = 0; i < queries.length && !outdated(); i += parallel)
      ...await Future.wait(
        queries
            .skip(i)
            .take(parallel)
            .map((q) async => (q, await next(q, limit: limit))),
      ),
  ];
}
