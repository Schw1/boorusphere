import 'dart:convert';
import 'dart:typed_data';

import 'package:boorusphere/data/dio/app_dio.dart';
import 'package:boorusphere/data/repository/booru/booru_repo.dart';
import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/parser/danbooru_json_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../presentation/state/app_version_test.dart';

final _danbooru = Server(
  id: 'Danbooru',
  homepage: 'https://d.example.org',
  searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
  searchParserId: DanbooruJsonParser().id,
);

/// Answers by the tags asked for: a status, and how many posts.
class _Danbooru implements HttpClientAdapter {
  _Danbooru(this.answer);

  final (int, int) Function(String tags) answer;
  final asked = <Uri>[];

  List<String> get tags => [
    for (final it in asked)
      it.queryParameters['tags']!.replaceAll(RegExp(' +'), ' '),
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    final (status, count) = answer(options.uri.queryParameters['tags']!);
    return ResponseBody.fromString(
      jsonEncode([
        for (var id = 1; id <= count; id++)
          {
            'id': id,
            'file_url': 'https://d.example.org/$id.jpg',
            'large_file_url': 'https://d.example.org/$id.jpg',
            'preview_file_url': 'https://d.example.org/$id.jpg',
            'image_width': 10,
            'image_height': 10,
            'tag_string': 'vtuber',
          },
      ]),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const option = PageOption(
    query: 'vtuber -rating:explicit',
    searchRating: BooruRating.all,
    random: true,
    limit: 30,
  );

  Future<(int, _Danbooru)> load(
    (int, int) Function(String tags) answer, {
    PageOption option = option,
    int index = 0,
  }) async {
    final server = _Danbooru(answer);
    final repo = BooruRepo(
      parsers: [DanbooruJsonParser()],
      client: AppDio(cookieJar: CookieJar(), envRepo: FakeEnvRepo())
        ..httpClientAdapter = server,
      server: _danbooru,
      serverState: ServerState(),
    );
    return ((await repo.getPage(option, index)).length, server);
  }

  test('random posts are drawn, not sorted', () async {
    final (found, server) = await load((_) => (200, 30));
    expect(found, 30);
    expect(server.tags.single, 'vtuber -rating:explicit random:30');
  });

  test('each further page is another draw', () async {
    final (_, server) = await load((_) => (200, 30), index: 4);
    expect(server.asked.single.queryParameters['page'], '1');
  });

  test('if the draw times out it is sorted, without retries before', () async {
    final (found, server) = await load(
      (tags) => tags.contains('random:30') ? (500, 0) : (200, 5),
      index: 1,
    );
    expect(found, 5);
    expect(server.tags, [
      'vtuber -rating:explicit random:30',
      'vtuber -rating:explicit order:random',
    ]);
    expect(server.asked.last.queryParameters['page'], '2');
  });

  test('a server that does not know the draw is asked to sort', () async {
    final (found, _) = await load(
      (tags) => tags.contains('order:random') ? (200, 7) : (200, 0),
    );
    expect(found, 7);
  });

  test('without random nothing changes', () async {
    final (_, server) = await load(
      (_) => (200, 3),
      option: option.copyWith(random: false),
    );
    expect(server.tags.single, 'vtuber -rating:explicit');
  });
}
