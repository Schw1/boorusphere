import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/nhentai_tags.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_auth_store.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:dio/dio.dart';
import 'package:dio_smart_retry/dio_smart_retry.dart';
import 'package:logging/logging.dart';

class BooruRepo implements ImageboardRepo {
  BooruRepo({
    required this.parsers,
    required this.client,
    required this.server,
    required this.serverState,
  });

  final Iterable<BooruParser> parsers;
  final Dio client;
  final ServerState serverState;

  final _opt = Options(validateStatus: (it) => it == 200);
  final _log = Logger('BooruRepo');

  /// nhentai has no random order: its result pages are visited in a random
  /// order (fixed by the search's seed), and each page is shuffled.
  final Map<String, List<int>> _randomPageOrder = {};

  @override
  final Server server;

  Future<Response> _request(
    String url,
    BooruParser parser, {
    bool retry = true,
  }) {
    return client.get(
      url,
      options: _opt.copyWith(
        headers: {
          ...parser.headers,
          ...ServerAuthStore.headersFor(server, url),
        },
      )..disableRetry = !retry,
    );
  }

  @override
  Future<Set<Suggestion>> getSuggestion(String word) async {
    if (NhentaiJsonParser.isNhentai(server)) {
      final tags = NhentaiTags.instance;
      await tags.ensureLoaded(client);
      return {
        for (final (token, count) in tags.suggest(word))
          Suggestion(token, count),
      };
    }

    final own = _parserOf(server.suggestionParserId);
    final res = await _request(server.suggestionUrlsOf(word), own);
    final parser = await _resolve(
      'getSuggestion',
      own,
      (it) => it.canParseSuggestion(res),
      (id) => server.copyWith(suggestionParserId: id),
    );
    return parser.parseSuggestion(server, res).toSet();
  }

  BooruParser _parserOf(String id) =>
      parsers.firstWhere((it) => it.id == id, orElse: NoParser.new);

  /// The parser for a response: the server's [own] if it can read it,
  /// otherwise the first that can, which then becomes the server's.
  Future<BooruParser> _resolve(
    String caller,
    BooruParser own,
    bool Function(BooruParser it) canParse,
    Server Function(String id) remember,
  ) async {
    if (canParse(own)) {
      _log.i('$caller(${server.name}): using ${own.id}_parser');
      return own;
    }

    final found = parsers.firstWhere(canParse, orElse: NoParser.new);
    if (found.id.isNotEmpty) {
      _log.i(
        '$caller(${server.name}): parser resolved, now using ${found.id}_parser',
      );
      await serverState.edit(server, remember(found.id));
    }
    return found;
  }

  @override
  Future<Set<Post>> getPage(PageOption option, int index) async {
    final own = _parserOf(server.searchParserId);
    if (own is NhentaiJsonParser) {
      // Tag names for the tag ids of the results (blocking, details); wait
      // a moment for the stored list, the download continues in the
      // background.
      await NhentaiTags.instance
          .ensureLoaded(client)
          .timeout(const Duration(seconds: 3), onTimeout: () {});
      if (option.random) return _nhentaiRandomPage(own, option, index);
    }

    if (option.random && server.hasQuickRandom) {
      final posts = await _quickRandomPage(own, option);
      if (posts.isNotEmpty) return posts;
    }

    final res = await _request(
      server.searchUrlOf(option, page: index + own.pageOffset),
      own,
    );
    final parser = await _resolve(
      'getPage',
      own,
      (it) => it.canParsePage(res),
      (id) => server.copyWith(searchParserId: id),
    );
    return parser.parsePage(server, res).toSet();
  }

  /// Random posts the quick way ([Server.hasQuickRandom]); none if that
  /// doesn't work: for rare tags it can take longer than sorting them, and
  /// other servers with Danbooru's API may not know it.
  Future<Set<Post>> _quickRandomPage(
    BooruParser parser,
    PageOption option,
  ) async {
    try {
      final res = await _request(
        server.searchUrlOf(option, page: 1, quickRandom: true),
        parser,
        retry: false,
      );
      if (!parser.canParsePage(res)) return const {};
      return parser.parsePage(server, res).toSet();
    } on DioException catch (e) {
      // not reachable: asking in another way doesn't help
      if (e.type != DioExceptionType.badResponse) rethrow;
      _log.w('getPage(${server.name}): no quick random: ${e.message}');
      return const {};
    }
  }

  Future<Set<Post>> _nhentaiRandomPage(
    NhentaiJsonParser parser,
    PageOption option,
    int index,
  ) async {
    final key = '${option.query}|${option.sort}|${option.seed}';
    var order = _randomPageOrder[key];
    if (order == null) {
      final first = await _request(server.searchUrlOf(option, page: 1), parser);
      final data = first.data;
      final pages = data is Map && data['num_pages'] is int
          ? data['num_pages'] as int
          : 0;
      order = randomPageOrder(pages, option.seed);
      _randomPageOrder[key] = order;
    }
    if (index >= order.length) return {};

    final res = await _request(
      server.searchUrlOf(option, page: order[index]),
      parser,
    );
    if (!parser.canParsePage(res)) return {};
    final posts = parser.parsePage(server, res).toList()
      ..shuffle(Random(option.seed ^ index));
    return posts.toSet();
  }

  /// Pages 1..[pages] in a random order that only depends on [seed].
  static List<int> randomPageOrder(int pages, int seed) =>
      [for (var i = 1; i <= pages; i++) i]..shuffle(Random(seed));
}
