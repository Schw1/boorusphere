import 'dart:async';
import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/monbooru_library.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = Server(id: 'A');
const _b = Server(id: 'B');

void main() {
  setUp(MonbooruLibrary.reset);

  test('random pages of each server, one seed, kept for a while', () async {
    final asked = <(String, PageOption, int)>[];
    Future<Iterable<Post>> fetch(Server server, PageOption option, int n) {
      asked.add((server.id, option, n));
      return Future.value([Post(id: n, serverId: server.id)]);
    }

    final posts = await MonbooruLibrary.sample(
      [_a, _b],
      rating: BooruRating.all,
      fetch: fetch,
      random: Random(1),
    );
    // 600 posts in pages of 100, split over two servers: 3 pages each
    expect(asked.map((it) => (it.$1, it.$3)), [
      for (final server in ['A', 'B'])
        for (var n = 0; n < 3; n++) (server, n),
    ]);
    expect(asked.map((it) => it.$2).toSet(), hasLength(1));
    final option = asked.first.$2;
    expect(option.random, isTrue);
    expect(option.limit, MonbooruLibrary.pageSize);
    expect(option.searchRating, BooruRating.all);
    expect(posts, hasLength(6));

    // kept: not fetched again
    asked.clear();
    final again = await MonbooruLibrary.sample(
      [_a, _b],
      rating: BooruRating.all,
      fetch: fetch,
    );
    expect(asked, isEmpty);
    expect(again, posts);

    // other servers: a new sample
    await MonbooruLibrary.sample([_a], rating: BooruRating.all, fetch: fetch);
    expect(asked.map((it) => (it.$1, it.$3)), [
      for (var n = 0; n < 6; n++) ('A', n),
    ]);
  });

  test('no server reachable and no sample yet: nothing', () async {
    Future<Iterable<Post>> failing(Server server, PageOption option, int n) =>
        Future.error(Exception('offline'));
    expect(
      await MonbooruLibrary.sample(
        [_a],
        rating: BooruRating.all,
        fetch: failing,
      ),
      isEmpty,
    );
    expect(
      await MonbooruLibrary.sample([], rating: BooruRating.all, fetch: failing),
      isEmpty,
    );
  });

  // widget tests run on a fake clock
  testWidgets('a server that does not answer is waited for only so long', (
    tester,
  ) async {
    List<Post>? result;
    unawaited(
      MonbooruLibrary.sample(
        [_a],
        rating: BooruRating.all,
        fetch: (server, option, n) => Completer<Iterable<Post>>().future,
      ).then((it) => result = it),
    );
    await tester.pump(MonbooruLibrary.timeout - const Duration(seconds: 1));
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(result, isEmpty);
  });

  testWidgets('a slow page does not cost the others', (tester) async {
    List<Post>? result;
    unawaited(
      MonbooruLibrary.sample(
        [_a],
        rating: BooruRating.all,
        fetch: (server, option, n) async => n == 5
            ? await Completer<Iterable<Post>>().future
            : [Post(id: n, serverId: server.id)],
      ).then((it) => result = it),
    );
    await tester.pump(MonbooruLibrary.timeout + const Duration(seconds: 1));
    expect(result, hasLength(5));
  });
}
