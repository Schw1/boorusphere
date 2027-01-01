import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/for_you_seen.dart';
import 'package:boorusphere/data/repository/for_you_snapshots.dart';
import 'package:boorusphere/data/repository/for_you_sources.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_page.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';

import '../presentation/state/app_version_test.dart';
import '../utils/widget.dart';

const _booru = Server(id: 'D', homepage: 'https://d.example.org');
const _nhentai = Server(
  id: 'N',
  homepage: 'https://n.example.org',
  searchParserId: NhentaiJsonParser.parserId,
);

class _Servers extends ServerState {
  _Servers(this.server);

  final Server server;

  @override
  Iterable<Server> build() => [server];
}

class _NoBlockedTags extends TagsBlockerState {
  @override
  Map<int, BooruTag> build() => const {};
}

class _Box extends Mock implements Box<String> {}

typedef _Answer = Future<List<Post>> Function(PageOption option, int page);

/// A booru that gives [answer] and remembers what it was [asked].
class _Repo implements ImageboardRepo {
  _Repo(this.server, this.answer);

  @override
  final Server server;
  final _Answer answer;
  final asked = <({String query, int page, bool random})>[];

  @override
  Future<Set<Suggestion>> getSuggestion(String word) async => const {};

  @override
  Future<List<Post>> getPage(PageOption option, int index) {
    asked.add((query: option.query, page: index, random: option.random));
    return answer(option, index);
  }
}

void main() {
  late ForYouFeedback feedback;
  late FakeSettingsRepo settings;
  late ForYouSeen seen;
  late ForYouArtists artists;
  late ForYouSnapshots snapshots;

  /// Ids of its own for each query and page.
  final queryIds = <String, int>{};
  int idOf(PageOption option, int page, int i) =>
      (queryIds.putIfAbsent(option.query, () => queryIds.length + 1) * 100 +
              page) *
          1000 +
      i;

  Post post(int id, List<String> tags, {String md5 = ''}) => Post(
    id: id,
    serverId: 'D',
    tags: tags,
    md5: md5,
    width: 100,
    height: 100,
  );

  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('for_you_page').path);
    await ForYouFeedback.openBoxes();
    feedback = ForYouFeedback.fromOpenBoxes();
    await ForYouArtists.openBoxes();
    artists = ForYouArtists.fromOpenBoxes();
  });

  tearDownAll(Hive.close);

  setUp(() {
    settings = FakeSettingsRepo();
    seen = ForYouSeen();
    snapshots = ForYouSnapshots();
    queryIds.clear();
  });

  Future<_Repo> open(
    WidgetTester tester, {
    Server server = _booru,
    required List<Post> favorites,
    required _Answer answer,
  }) async {
    final history = _Box();
    when(() => history.values).thenReturn(const []);
    final repo = _Repo(server, answer);
    await pumpScreen(
      tester,
      ForYouPage(session: SearchSession(serverId: server.id)),
      overrides: [
        serverStateProvider.overrideWith(() => _Servers(server)),
        imageboardRepoProvider.overrideWith((ref, _) => repo),
        envRepoProvider.overrideWithValue(FakeEnvRepo()),
        settingsRepoProvider.overrideWithValue(settings),
        favoritePostRepoProvider.overrideWithValue(
          FakeFavoritesRepo(favorites),
        ),
        downloadsRepoProvider.overrideWithValue(FakeDownloadsRepo()),
        forYouArtistsStoreProvider.overrideWithValue(artists),
        forYouSnapshotStoreProvider.overrideWithValue(snapshots),
        tagsBlockerStateProvider.overrideWith(_NoBlockedTags.new),
        monbooruHistoryStoreProvider.overrideWithValue(
          MonbooruHistory(history),
        ),
        forYouFeedbackStoreProvider.overrideWithValue(feedback),
        forYouSeenStoreProvider.overrideWithValue(seen),
        forYouSourcesStoreProvider.overrideWithValue(ForYouSources()),
      ],
    );
    await tester.pump();
    return repo;
  }

  List<Post> shown(WidgetTester tester) {
    final timeline = find.byType(Timeline);
    if (timeline.evaluate().isEmpty) return const [];
    return tester.widget<Timeline>(timeline).posts.toList();
  }

  Future<List<Post>> loadMore(WidgetTester tester) async {
    final before = shown(tester).length;
    final controller = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    for (var i = 0; i < 12 && shown(tester).length == before; i++) {
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      await tester.pump();
    }
    return shown(tester).skip(before).toList();
  }

  final catGirls = [
    for (var i = 1; i <= 5; i++) post(i, ['cat_girl']),
  ];

  /// Likes for ten tags, so a refresh has enough to pick from.
  final manyTags = [
    for (var i = 1; i <= 20; i++) post(i, ['liked${i % 10}']),
  ];

  /// [count] posts a page, each with one of eight tags new to the user.
  _Answer withNewTags(int count) =>
      (option, page) async => [
        for (var i = 0; i < count; i++)
          post(idOf(option, page, i), [option.query, 'new${i % 8}']),
      ];

  bool isNew(Post post) => !post.tags.first.startsWith('liked');

  testWidgets('loading more brings new posts, not known ones', (tester) async {
    settings.values[Setting.forYouNewShare.name] = 0;
    settings.values[Setting.forYouOrder.name] = 'random';
    // on each page after the first, only the last ten are new
    const option = PageOption(query: 'cat_girl');
    for (var page = 1; page < 9; page++) {
      for (var i = 0; i < 90; i++) {
        seen.mark('${idOf(option, page, i)}-D');
      }
    }
    await open(
      tester,
      favorites: catGirls,
      answer: (option, page) async => [
        for (var i = 0; i < 100; i++)
          post(idOf(option, page, i), const ['cat_girl']),
      ],
    );
    expect(shown(tester), hasLength(100));

    final more = await loadMore(tester);
    expect(more, hasLength(20));
    expect(more.every((it) => it.id % 1000 >= 90), isTrue);
  });

  testWidgets('with nothing new left, known posts fill the feed', (
    tester,
  ) async {
    await tester.runAsync(
      () => feedback.setTag('glasses', ForYouTagChoice.never),
    );
    const option = PageOption(query: 'cat_girl');
    for (var i = 0; i < 75; i++) {
      seen.mark('${idOf(option, 0, i)}-D');
    }
    final repo = await open(
      tester,
      favorites: catGirls,
      // the other 25 are never to be shown
      answer: (option, page) async => [
        if (page == 0)
          for (var i = 0; i < 100; i++)
            post(idOf(option, page, i), ['cat_girl', if (i >= 75) 'glasses']),
      ],
    );
    expect(shown(tester), hasLength(20));
    expect(shown(tester).any((it) => it.tags.contains('glasses')), isFalse);

    // the rest of them on scrolling on, without asking again
    final asked = repo.asked.length;
    expect(await loadMore(tester), hasLength(20));
    expect(repo.asked, hasLength(asked));
    await tester.runAsync(() => feedback.setTag('glasses', null));
  });

  testWidgets('a picture seen on another booru does not come back', (
    tester,
  ) async {
    String md5(int i) => '$i'.padLeft(32, '0');
    for (var i = 0; i < 10; i++) {
      seen.mark('$i-Other', md5: md5(i));
    }
    await open(
      tester,
      favorites: catGirls,
      answer: (option, page) async => [
        if (page == 0)
          for (var i = 0; i < 40; i++)
            post(1000 + i, const ['cat_girl'], md5: md5(i)),
      ],
    );
    expect(shown(tester), hasLength(30));
    expect(shown(tester).every((it) => it.id >= 1010), isTrue);
  });

  for (final percent in [0, 5, 20, 50]) {
    testWidgets('the slider at $percent % is the share of new posts', (
      tester,
    ) async {
      settings.values[Setting.forYouNewShare.name] = percent;
      await open(tester, favorites: manyTags, answer: withNewTags(24));
      final posts = shown(tester);
      final fresh = posts.where(isNew).length / posts.length;
      expect(fresh, lessThanOrEqualTo(percent / 100 + 0.01));
      if (percent < 50) expect(fresh, closeTo(percent / 100, 0.02));
      if (percent == 50) expect(fresh, greaterThan(0.2));
    });
  }

  testWidgets('a refresh makes a load under way outdated', (tester) async {
    final repo = await open(
      tester,
      favorites: manyTags,
      answer: (option, page) async {
        await Future<void>.delayed(const Duration(seconds: 2));
        return withNewTags(24)(option, page);
      },
    );
    await tester.tap(find.byTooltip('Your feedback'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.drag(find.byType(Slider), const Offset(-600, 0));
    await tester.pump();
    expect(settings.values[Setting.forYouNewShare.name], 0);
    await tester.tapAt(const Offset(10, 10));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    // the eight searches of the second load only
    expect(shown(tester), hasLength(8 * 24));
    expect(shown(tester).any(isNew), isFalse);
    // the first one stopped after the searches it had already sent
    expect(repo.asked, hasLength(5 + 8));
  });

  testWidgets('a pair the booru refuses: the tag alone, in the order chosen', (
    tester,
  ) async {
    settings.values[Setting.forYouOrder.name] = 'random';
    final repo = await open(
      tester,
      favorites: [
        for (var i = 1; i <= 5; i++)
          Post(
            id: i,
            serverId: 'D',
            tags: ['miku', if (i > 1) 'twintails'],
            tagsCharacter: const ['miku'],
          ),
        for (var i = 6; i <= 9; i++) post(i, const ['twintails']),
        // or the tags would be in too many posts to say anything
        for (var i = 10; i <= 16; i++) post(i, const []),
      ],
      answer: (option, page) async => option.query.contains(' ')
          ? throw Exception('too many tags')
          : [
              for (var i = 0; i < 30; i++)
                post(idOf(option, page, i), [option.query]),
            ],
    );
    final pairs = repo.asked.where((it) => it.query.contains(' '));
    expect(pairs, hasLength(1));
    expect(pairs.single.random, isFalse);
    final alone = repo.asked.where((it) => !it.query.contains(' '));
    expect(alone.map((it) => it.query).toSet(), {'miku', 'twintails'});
    expect(alone.every((it) => it.random && it.page == 0), isTrue);
  });

  testWidgets('nhentai is asked five times at most, also for much new', (
    tester,
  ) async {
    settings.values[Setting.forYouNewShare.name] = 50;
    final repo = await open(
      tester,
      server: _nhentai,
      favorites: [
        for (final it in manyTags) it.copyWith(serverId: _nhentai.id),
      ],
      answer: (option, page) async => [
        for (final it in await withNewTags(40)(option, page))
          it.copyWith(serverId: _nhentai.id),
      ],
    );
    expect(repo.asked, hasLength(lessThanOrEqualTo(5)));
    expect(shown(tester), isNotEmpty);
  });
}
