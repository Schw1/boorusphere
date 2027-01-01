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
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_page.dart';
import 'package:boorusphere/presentation/screens/for_you/similar_page.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/post/post_reasons.dart';
import 'package:boorusphere/presentation/screens/post/post_viewer.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class _BlockedTags extends TagsBlockerState {
  _BlockedTags(this.names);

  final List<String> names;

  @override
  Map<int, BooruTag> build() => {
    for (final (i, name) in names.indexed) i: BooruTag(name: name),
  };
}

class _Box extends Mock implements Box<String> {}

class _Env extends FakeEnvRepo {
  @override
  int get sdkVersion => 99;
}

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
  late ForYouSources sources;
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
    // in memory: writes to files don't finish inside a widget test
    artists = ForYouArtists(
      await Hive.openBox<int>('choices', bytes: Uint8List(0)),
      await Hive.openBox<int>('artists_seen', bytes: Uint8List(0)),
    );
  });

  tearDownAll(Hive.close);

  setUp(() {
    settings = FakeSettingsRepo();
    seen = ForYouSeen();
    sources = ForYouSources();
    snapshots = ForYouSnapshots();
    queryIds.clear();
  });

  Future<_Repo> open(
    WidgetTester tester, {
    Server server = _booru,
    required List<Post> favorites,
    required _Answer answer,
    List<Post> downloads = const [],
    List<String> blocked = const [],
    Widget? page,
  }) async {
    final history = _Box();
    when(() => history.values).thenReturn(const []);
    final repo = _Repo(server, answer);
    await pumpScreen(
      tester,
      page ?? ForYouPage(session: SearchSession(serverId: server.id)),
      overrides: [
        serverStateProvider.overrideWith(() => _Servers(server)),
        imageboardRepoProvider.overrideWith((ref, _) => repo),
        envRepoProvider.overrideWithValue(_Env()),
        settingsRepoProvider.overrideWithValue(settings),
        favoritePostRepoProvider.overrideWithValue(
          FakeFavoritesRepo(favorites),
        ),
        downloadsRepoProvider.overrideWithValue(FakeDownloadsRepo(downloads)),
        forYouArtistsStoreProvider.overrideWithValue(artists),
        forYouSnapshotStoreProvider.overrideWithValue(snapshots),
        tagsBlockerStateProvider.overrideWith(() => _BlockedTags(blocked)),
        monbooruHistoryStoreProvider.overrideWithValue(
          MonbooruHistory(history),
        ),
        forYouFeedbackStoreProvider.overrideWithValue(feedback),
        forYouSeenStoreProvider.overrideWithValue(seen),
        forYouSourcesStoreProvider.overrideWithValue(sources),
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

  /// Lets animations run; the placeholders of pictures never end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Leaves the page, as if the app was closed.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  /// Three hundred posts a page, so the feed is longer than the screen.
  Future<List<Post>> longPages(PageOption option, int page) async => [
    for (var i = 0; i < 300; i++)
      post(idOf(option, page, i), const ['cat_girl']),
  ];

  group('the feed is kept', () {
    setUp(() => settings.values[Setting.forYouNewShare.name] = 0);

    testWidgets('after a restart, at the post it was left at', (tester) async {
      await open(tester, favorites: catGirls, answer: longPages);
      final before = shown(tester);
      final controller = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -6000));
      await settle(tester);
      expect(controller.offset, greaterThan(3000));
      // the app goes to the background, and is closed there
      for (final it in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(it);
      }
      await leave(tester);
      for (final it in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(it);
      }

      final repo = await open(tester, favorites: catGirls, answer: longPages);
      await settle(tester);
      expect(repo.asked, isEmpty);
      final after = shown(tester);
      expect(before, containsAllInOrder(after.take(50)));
      final again = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      expect(again.offset, greaterThan(1000));
    });

    testWidgets('and the one before a refresh can be brought back', (
      tester,
    ) async {
      await open(tester, favorites: manyTags, answer: withNewTags(24));
      final first = shown(tester);
      expect(find.text('Previous feed'), findsNothing);

      await tester.tap(find.byTooltip('Other tags'));
      await tester.pump();
      await tester.pump();
      final second = shown(tester);
      expect(second, isNot(first));

      await tester.tap(find.text('Previous feed'));
      await tester.pump();
      await tester.pump();
      expect(shown(tester), first);

      await tester.tap(find.text('Previous feed'));
      await tester.pump();
      await tester.pump();
      expect(shown(tester), second);
    });

    testWidgets('without the tags that were blocked since', (tester) async {
      await open(
        tester,
        favorites: catGirls,
        answer: (option, page) async => [
          for (var i = 0; i < 60; i++)
            post(idOf(option, page, i), ['cat_girl', if (i.isOdd) 'glasses']),
        ],
      );
      expect(shown(tester), hasLength(60));
      await leave(tester);

      await open(
        tester,
        favorites: catGirls,
        blocked: ['glasses'],
        answer: longPages,
      );
      expect(shown(tester), hasLength(30));
    });

    testWidgets('but not for another rating', (tester) async {
      settings.values[Setting.searchRating.name] = BooruRating.all;
      await open(tester, favorites: catGirls, answer: longPages);
      await leave(tester);

      settings.values[Setting.searchRating.name] = BooruRating.safe;
      var posts = 0;
      final repo = await open(
        tester,
        favorites: catGirls,
        answer: (option, page) async {
          posts++;
          return const [];
        },
      );
      expect(posts, greaterThan(0));
      expect(repo.asked, isNotEmpty);
      expect(shown(tester), isEmpty);
      expect(find.text('Previous feed'), findsNothing);
    });
  });

  testWidgets('downloads count as likes and do not come up again', (
    tester,
  ) async {
    final repo = await open(
      tester,
      favorites: const [],
      downloads: catGirls,
      answer: (option, page) async => [
        if (page == 0) ...[
          ...catGirls,
          for (var i = 0; i < 30; i++)
            post(idOf(option, page, i), const ['cat_girl']),
        ],
      ],
    );
    expect(repo.asked.first.query, 'cat_girl');
    expect(shown(tester), hasLength(30));
    expect(shown(tester).any((it) => it.id <= 5), isFalse);
  });

  testWidgets('versions of a picture are one tile and count as seen', (
    tester,
  ) async {
    await open(
      tester,
      favorites: catGirls,
      answer: (option, page) async => [
        if (page == 0)
          for (var i = 0; i < 40; i++)
            post(1000 + i, const ['cat_girl']).copyWith(
              parentId: i > 0 && i < 5 ? 1000 : 0,
              hasChildren: i == 0,
            ),
      ],
    );
    expect(shown(tester), hasLength(36));
    expect(find.text('+4'), findsOneWidget);
    expect([
      for (var i = 0; i < 5; i++) seen.contains('${1000 + i}-D'),
    ], everyElement(isTrue));
  });

  testWidgets('the post viewer: a button for the versions, and more posts', (
    tester,
  ) async {
    // the viewer keeps the screen on
    const codec = StandardMessageCodec();
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => codec.encodeMessage(<Object?>[null]),
    );
    // the first page first: newest starts at one of the first few by chance
    settings.values[Setting.forYouOrder.name] = 'random';
    await open(
      tester,
      favorites: catGirls,
      answer: (option, page) async => [
        if (page < 3)
          for (var i = 0; i < 40; i++)
            post(idOf(option, page, i), const ['cat_girl']).copyWith(
              // the first five of a page are one picture
              parentId: i < 5 ? idOf(option, page, 0) : 0,
            ),
      ],
    );
    final before = shown(tester).length;
    final tile = find.byWidgetPredicate(
      (it) => it is Hero && it.tag == shown(tester).first.viewId,
    );
    await tester.tap(tile);
    await settle(tester);
    expect(find.text('#1 of $before'), findsOneWidget);
    Finder inViewer(Finder finder) =>
        find.descendant(of: find.byType(PostViewer), matching: finder);
    expect(inViewer(find.text('+4')), findsOneWidget);
    expect(inViewer(find.byTooltip('More like this')), findsOneWidget);

    await loadMore(tester);
    await settle(tester);
    final after = shown(tester).length;
    expect(after, greaterThan(before));
    expect(find.text('#1 of $after'), findsOneWidget);
    await leave(tester);
  });

  group('artists', () {
    Post by(String artist, int id) => Post(
      id: id,
      serverId: 'D',
      tags: [artist],
      tagsArtist: [artist],
      width: 100,
      height: 100,
    );
    final liked = [by('someone', 1), by('someone', 2), by('other', 3)];

    Future<void> openTab(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(Tab, 'Artists'));
      await settle(tester);
    }

    testWidgets('new posts since the last visit are first and marked', (
      tester,
    ) async {
      var newest = 110;
      Future<List<Post>> answer(PageOption option, int page) async => [
        if (page == 0)
          for (var id = newest; id > 100; id--) by(option.query, id),
      ];

      await open(tester, favorites: liked, answer: answer);
      await openTab(tester);
      // the first visit: nothing to compare with
      expect(find.text('New'), findsNothing);
      expect(shown(tester).map((it) => it.id), [
        for (var id = 110; id > 100; id--) id,
      ]);
      await leave(tester);

      newest = 112;
      await open(tester, favorites: liked, answer: answer);
      await tester.pump();
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );
      await openTab(tester);
      expect(find.text('New'), findsNWidgets(2));
      expect(shown(tester).first.id, 112);
      // whose they are
      expect(
        find.descendant(
          of: find.widgetWithText(InputChip, 'someone'),
          matching: find.byType(Badge),
        ),
        findsOneWidget,
      );
      await leave(tester);

      // looked at: not new anymore
      await open(tester, favorites: liked, answer: answer);
      await openTab(tester);
      expect(find.text('New'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(InputChip),
          matching: find.byType(Badge),
        ),
        findsNothing,
      );
    });

    testWidgets('only artists liked several times or followed', (tester) async {
      final repo = await open(
        tester,
        favorites: liked,
        answer: (option, page) async => [by(option.query, 500)],
      );
      await openTab(tester);
      expect(find.widgetWithText(InputChip, 'someone'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'other'), findsNothing);

      await tester.tap(find.byTooltip('Your artists'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'Third One');
      await tester.tap(find.byTooltip('Follow'));
      await settle(tester);
      expect(find.widgetWithText(InputChip, 'third_one'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(repo.asked.map((it) => it.query), contains('third_one'));
      await artists.choose('third_one', null);
    });
  });

  testWidgets('more like this: the most alike first, never the post itself', (
    tester,
  ) async {
    final source = post(1, const ['lantern', 'rain', '1girl']);
    final repo = await open(
      tester,
      favorites: const [],
      page: SimilarPage(post: source),
      answer: (option, page) async => [
        if (page == 0) ...[
          source,
          if (option.query.isEmpty)
            for (var i = 0; i < 50; i++) post(900 + i, const ['1girl'])
          else ...[
            post(10, const ['lantern', '1girl']),
            post(11, const ['lantern', 'rain', '1girl']),
            post(12, const ['rain']).copyWith(parentId: 1),
          ],
        ],
      ],
    );
    await tester.pump();
    expect(repo.asked.map((it) => it.query), contains(''));
    expect(repo.asked.map((it) => it.query), isNot(contains('1girl')));
    expect(shown(tester).map((it) => it.id), [11, 10]);
  });

  testWidgets('the details tell why a post is in the feed', (tester) async {
    await open(tester, favorites: catGirls, answer: longPages);
    final fromFeed = shown(tester).first;
    expect(sources.tagsOf('${fromFeed.id}-D'), ['cat_girl']);

    Widget reasons(Post post) => Scaffold(
      body: PostReasons(post: post, onSearch: (_) {}),
    );
    await leave(tester);
    await open(
      tester,
      favorites: const [],
      page: reasons(fromFeed),
      answer: longPages,
    );
    expect(find.text('Found with'), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, 'cat_girl'));
    await settle(tester);
    expect(find.text('Less of this'), findsOneWidget);
    await leave(tester);

    await open(
      tester,
      favorites: const [],
      page: reasons(post(5, const ['cat_girl'])),
      answer: longPages,
    );
    expect(find.text('Found with'), findsNothing);
  });
}
