import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/saved_search.dart';
import 'package:boorusphere/data/repository/search_history/entity/search_history.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/app_state_repo.dart';
import 'package:boorusphere/domain/repository/env_repo.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/saved_searches.dart';
import 'package:boorusphere/presentation/provider/search_history_state.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/routes/app_router.dart';
import 'package:boorusphere/presentation/routes/app_router.gr.dart';
import 'package:boorusphere/presentation/screens/home/home_page.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';

import '../utils/widget.dart';

const _server = Server(id: 'D', homepage: 'http://192.168.0.1');

class _Servers extends ServerState {
  @override
  Iterable<Server> build() => const [_server];
}

class _NoBlockedTags extends TagsBlockerState {
  @override
  Map<int, BooruTag> build() => const {};
}

class _NoHistory extends SearchHistoryState {
  @override
  Map<int, SearchHistory> build() => const {};

  @override
  Future<void> save(String query, Server server) async {}
}

class _NoSavedSearches extends SavedSearches {
  @override
  List<SavedSearch> build() => const [];
}

class _Box extends Mock implements Box<String> {}

class _AppState extends Mock implements AppStateRepo {}

class _Env extends Mock implements EnvRepo {
  @override
  int get sdkVersion => 99;

  @override
  AppVersion get appVersion => AppVersion.zero;
}

/// Each search finds three versions of a picture and two other posts.
class _Repo extends Fake implements ImageboardRepo {
  @override
  Server get server => _server;

  @override
  Future<Set<Suggestion>> getSuggestion(String word) async => const {};

  @override
  Future<Iterable<Post>> getPage(PageOption option, int index) async => [
    if (index == 0)
      for (var id = 1; id <= 5; id++)
        Post(
          id: id,
          serverId: 'D',
          tags: const ['cat'],
          parentId: id == 2 || id == 3 ? 1 : 0,
          width: 100,
          height: 100,
        ),
  ];
}

void main() {
  late AppRouter router;
  late FakeSettingsRepo settings;
  late ForYouArtists artists;
  late ForYouFeedback feedback;

  // in memory: writes to files don't finish inside a widget test
  setUpAll(() async {
    Future<Box<T>> box<T>(String name) =>
        Hive.openBox<T>(name, bytes: Uint8List(0));
    artists = ForYouArtists(await box('choices'), await box('artists_seen'));
    feedback = ForYouFeedback(
      await box('tags'),
      await box('hidden'),
      await box('liked'),
    );
  });

  /// Lets animations run; the placeholders of pictures never end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openApp(WidgetTester tester) async {
    // the letters of the test font are wider than real ones
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await LocaleSettings.setLocale(AppLocale.en);
    final appState = _AppState();
    when(() => appState.version).thenReturn(AppVersion.zero);
    final history = _Box();
    when(() => history.values).thenReturn(const []);
    router = AppRouter();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          settingsRepoProvider.overrideWithValue(settings),
          downloadsRepoProvider.overrideWithValue(FakeDownloadsRepo()),
          envRepoProvider.overrideWithValue(_Env()),
          appStateRepoProvider.overrideWithValue(appState),
          serverStateProvider.overrideWith(_Servers.new),
          tagsBlockerStateProvider.overrideWith(_NoBlockedTags.new),
          searchHistoryStateProvider.overrideWith(_NoHistory.new),
          savedSearchesProvider.overrideWith(_NoSavedSearches.new),
          monbooruHistoryIsEmptyProvider.overrideWithValue(true),
          serverPinsProvider.overrideWithValue(const {}),
          monbooruHistoryStoreProvider.overrideWithValue(
            MonbooruHistory(history),
          ),
          favoritePostRepoProvider.overrideWithValue(FakeFavoritesRepo()),
          forYouArtistsStoreProvider.overrideWithValue(artists),
          forYouFeedbackStoreProvider.overrideWithValue(feedback),
          imageboardRepoProvider.overrideWith((ref, _) => _Repo()),
        ],
        child: TranslationProvider(
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> search(WidgetTester tester, String query) async {
    unawaited(
      router.push(
        HomeRoute(
          session: SearchSession(serverId: 'D', query: query),
        ),
      ),
    );
    await settle(tester);
  }

  setUp(() => settings = FakeSettingsRepo());

  testWidgets('a search has a button back to where it was opened', (
    tester,
  ) async {
    await openApp(tester);
    // nowhere to go back to
    expect(find.byTooltip('Back'), findsNothing);

    await search(tester, 'parent:1');
    expect(find.byTooltip('Back'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('parent:1'), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
    expect(router.canPop(), isFalse);
  });

  testWidgets(
    'a swipe from the edge goes back on iOS only',
    (tester) async {
      await openApp(tester);
      await search(tester, 'cat');
      await tester.dragFrom(const Offset(5, 300), const Offset(250, 0));
      await settle(tester);
      expect(router.canPop(), defaultTargetPlatform != TargetPlatform.iOS);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('the menu tells how many new posts artists have', (tester) async {
    await artists.choose('someone', ArtistChoice.follow);
    // of the five posts each search finds, two are new
    await artists.markSeen('D', {'someone': 3});
    addTearDown(() => artists.choose('someone', null));

    await openApp(tester);
    final tile = find.widgetWithText(ListTile, 'For you');
    expect(find.descendant(of: tile, matching: find.text('2')), findsOneWidget);
  });

  testWidgets('versions are one tile in searches if chosen', (tester) async {
    List<int> shown() => [
      for (final it in tester.widget<Timeline>(find.byType(Timeline)).posts)
        it.id,
    ];
    settings.values[Setting.postCollapseVariants.name] = true;
    await openApp(tester);
    await search(tester, 'cat');
    expect(shown(), [1, 4, 5]);
    expect(find.text('+2'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    // a search for the versions shows each of them
    await search(tester, 'parent:1');
    expect(shown(), [1, 2, 3, 4, 5]);
  });
}
