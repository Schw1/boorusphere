import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/for_you_snapshots.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/imageboards_repo.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_queue.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_page.dart';
import 'package:boorusphere/presentation/screens/for_you/for_you_rating.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/monbooru/monbooru_history_page.dart';
import 'package:boorusphere/presentation/screens/reading/continue_reading_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';

import '../presentation/state/app_version_test.dart';
import '../utils/widget.dart';

const _server = Server(id: 'Danbooru', homepage: 'https://d.example.org');

class _Servers extends ServerState {
  @override
  Iterable<Server> build() => const [_server];
}

class _Box extends Mock implements Box<String> {}

const _monbooru = Server(
  id: 'Monbooru',
  homepage: 'https://m.example.org',
  searchParserId: MonbooruJsonParser.parserId,
);

class _ServersWithMonbooru extends ServerState {
  @override
  Iterable<Server> build() => const [_server, _monbooru];
}

/// Monbooru: a library of six cat girls, at random; boorus: nothing.
class _LibraryRepo implements ImageboardRepo {
  _LibraryRepo(this.server);

  @override
  final Server server;

  final pages = <PageOption>[];

  @override
  Future<Set<Suggestion>> getSuggestion(String word) async => const {};

  @override
  Future<Set<Post>> getPage(PageOption option, int index) async {
    if (server.id != _monbooru.id || index > 0) return const {};
    pages.add(option);
    return {
      for (var id = 1; id <= 6; id++)
        Post(id: id, serverId: _monbooru.id, tags: const ['cat_girl']),
    };
  }
}

class _NoBlockedTags extends TagsBlockerState {
  @override
  Map<int, BooruTag> build() => const {};
}

void main() {
  group('Continue reading', () {
    Future<void> pumpPage(WidgetTester tester, List<Post> posts) => pumpScreen(
      tester,
      const ContinueReadingPage(),
      overrides: [
        serverStateProvider.overrideWith(_Servers.new),
        continueReadingProvider.overrideWith((ref) async => posts),
      ],
    );

    testWidgets('an empty list explains what shows up there', (tester) async {
      await pumpPage(tester, const []);
      await tester.pump();
      expect(
        find.text('Galleries and archives you start reading show up here.'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((it) => it is PopupMenuButton),
        findsNothing,
      );
    });

    testWidgets('posts of removed servers are left out', (tester) async {
      await pumpPage(tester, const [
        Post(id: 1, serverId: 'Removed', pageCount: 10),
      ]);
      await tester.pump();
      expect(
        find.text('Galleries and archives you start reading show up here.'),
        findsOneWidget,
      );
    });
  });

  group('Monbooru history', () {
    late _Box box;

    Future<void> pumpPage(
      WidgetTester tester,
      List<MonbooruHistoryEntry> entries, {
      MonbooruQueue? queue,
    }) => pumpScreen(
      tester,
      const MonbooruHistoryPage(),
      overrides: [
        serverStateProvider.overrideWith(_Servers.new),
        envRepoProvider.overrideWithValue(FakeEnvRepo()),
        settingsRepoProvider.overrideWithValue(FakeSettingsRepo()),
        monbooruHistoryStoreProvider.overrideWithValue(MonbooruHistory(box)),
        monbooruHistoryProvider.overrideWith((ref) async => entries),
        if (queue != null) monbooruQueueProvider.overrideWithValue(queue),
      ],
    );

    setUp(() {
      box = _Box();
      // nothing pending to look up when the page opens
      when(() => box.values).thenReturn(const []);
    });

    testWidgets('an empty history explains what shows up there', (
      tester,
    ) async {
      await pumpPage(tester, const []);
      await tester.pump();
      expect(
        find.text('Posts you send to Monbooru show up here with their result.'),
        findsOneWidget,
      );
    });

    testWidgets('sends without a result can be checked and sent again', (
      tester,
    ) async {
      final sent = <int>[];
      final queue = MonbooruQueue(
        pollInterval: const Duration(milliseconds: 1),
        tokenOf: (_) => '',
        sender: (post) async {
          sent.add(post.id);
          return const MonbooruSendResult.queued(5);
        },
        jobFetcher: (_) async => const MonbooruJobLookup.found(
          MonbooruJob(id: 5, status: 'succeeded', duplicate: 1),
        ),
      );
      await pumpPage(tester, [
        MonbooruHistoryEntry(
          post: const Post(id: 21, serverId: 'Danbooru'),
          time: DateTime(2026, 11, 10, 12),
          report: const MonbooruSendReport(unconfirmed: true),
        ),
      ], queue: queue);
      await tester.pump();
      await tester.tap(find.byTooltip("Check if it's in Monbooru"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      // no Monbooru server here, and no job to ask for
      expect(find.text('1 unclear'), findsOneWidget);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Send again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(sent, [21]);
      expect(
        queue.stateOf(const Post(id: 21, serverId: 'Danbooru')).isInMonbooru,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('each send shows its post, server and outcome', (tester) async {
      await pumpPage(tester, [
        MonbooruHistoryEntry(
          post: const Post(id: 11, serverId: 'Danbooru'),
          time: DateTime(2026, 11, 10, 12),
          jobId: 3,
          report: const MonbooruSendReport(outcome: MonbooruOutcome.added),
        ),
        MonbooruHistoryEntry(
          post: const Post(id: 12, serverId: 'Danbooru'),
          time: DateTime(2026, 11, 10, 11),
          report: const MonbooruSendReport(
            error: MonbooruError(MonbooruErrorKind.http, '500'),
          ),
        ),
        MonbooruHistoryEntry(
          post: const Post(id: 13, serverId: 'Danbooru'),
          time: DateTime(2026, 11, 10, 10),
          jobId: 4,
        ),
      ]);
      await tester.pump();

      expect(find.text('#11'), findsOneWidget);
      expect(find.text('#12'), findsOneWidget);
      expect(find.text('#13'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_done), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
      expect(find.textContaining('Waiting for monloader'), findsOneWidget);
      expect(find.textContaining('Danbooru ·'), findsNWidgets(3));
    });
  });

  group('For you', () {
    late ForYouFeedback feedback;
    late ForYouArtists artists;

    setUpAll(() async {
      Hive.init(Directory.systemTemp.createTempSync('for_you_page').path);
      await ForYouFeedback.openBoxes();
      feedback = ForYouFeedback.fromOpenBoxes();
      await ForYouArtists.openBoxes();
      artists = ForYouArtists.fromOpenBoxes();
      // set up front: writes to Hive don't finish inside a widget test
      await feedback.setTag('cat_ears', ForYouTagChoice.more);
      await feedback.setTag('glasses', ForYouTagChoice.less);
      await feedback.setTag('scarf', ForYouTagChoice.never);
      await feedback.hide(const [Post(id: 1, serverId: 'Danbooru')]);
      await feedback.hide([
        for (var id = 10; id < 13; id++)
          Post(id: id, serverId: 'Danbooru', tags: const ['muscular']),
      ]);
      await feedback.like(const Post(id: 2, serverId: 'Danbooru'));
    });

    tearDownAll(Hive.close);

    testWidgets('the feedback sheet lists what the user told the feed', (
      tester,
    ) async {
      final history = _Box();
      when(() => history.values).thenReturn(const []);
      await pumpScreen(
        tester,
        const ForYouPage(session: SearchSession(serverId: 'Danbooru')),
        overrides: [
          serverStateProvider.overrideWith(_Servers.new),
          envRepoProvider.overrideWithValue(FakeEnvRepo()),
          settingsRepoProvider.overrideWithValue(FakeSettingsRepo()),
          favoritePostRepoProvider.overrideWithValue(FakeFavoritesRepo()),
          downloadsRepoProvider.overrideWithValue(FakeDownloadsRepo()),
          forYouArtistsStoreProvider.overrideWithValue(artists),
          forYouSnapshotStoreProvider.overrideWithValue(ForYouSnapshots()),
          tagsBlockerStateProvider.overrideWith(_NoBlockedTags.new),
          monbooruHistoryStoreProvider.overrideWithValue(
            MonbooruHistory(history),
          ),
          forYouFeedbackStoreProvider.overrideWithValue(feedback),
        ],
      );
      await tester.pump();

      // without favorites, a tag the user wants more of still makes a feed
      expect(find.text('cat_ears'), findsOneWidget);

      await tester.tap(find.byTooltip('Your feedback'));
      await tester.pumpAndSettle();
      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      expect(inSheet('Learned from 1 post'), findsOneWidget);
      expect(inSheet('1 with a thumbs up'), findsOneWidget);
      expect(inSheet('New discoveries: 20 %'), findsOneWidget);
      // further down the sheet
      Future<void> scrollTo(Finder finder) => tester.scrollUntilVisible(
        finder,
        100,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await scrollTo(inSheet('Never shown'));
      expect(inSheet('More like this'), findsOneWidget);
      expect(inSheet('cat_ears'), findsOneWidget);
      expect(inSheet('Less of this'), findsOneWidget);
      expect(inSheet('glasses'), findsOneWidget);
      expect(inSheet('Never shown'), findsOneWidget);
      expect(inSheet('scarf'), findsOneWidget);
      // in three posts with a thumbs down, in none that is liked
      await scrollTo(inSheet('muscular'));
      expect(inSheet('Often in your thumbs down'), findsOneWidget);
      expect(inSheet('In 3 posts marked as not interesting'), findsOneWidget);
      await scrollTo(inSheet('4 posts marked as not interesting'));
      expect(inSheet('1 post with a thumbs up'), findsOneWidget);
      expect(inSheet('Show again'), findsOneWidget);
    });

    testWidgets('the Monbooru library counts like favorites', (tester) async {
      final history = _Box();
      when(() => history.values).thenReturn(const []);
      final repos = <String, _LibraryRepo>{};
      await pumpScreen(
        tester,
        const ForYouPage(session: SearchSession(serverId: 'Danbooru')),
        overrides: [
          serverStateProvider.overrideWith(_ServersWithMonbooru.new),
          imageboardRepoProvider.overrideWith(
            (ref, server) =>
                repos.putIfAbsent(server.id, () => _LibraryRepo(server)),
          ),
          envRepoProvider.overrideWithValue(FakeEnvRepo()),
          settingsRepoProvider.overrideWithValue(FakeSettingsRepo()),
          favoritePostRepoProvider.overrideWithValue(FakeFavoritesRepo()),
          downloadsRepoProvider.overrideWithValue(FakeDownloadsRepo()),
          forYouArtistsStoreProvider.overrideWithValue(artists),
          forYouSnapshotStoreProvider.overrideWithValue(ForYouSnapshots()),
          tagsBlockerStateProvider.overrideWith(_NoBlockedTags.new),
          monbooruHistoryStoreProvider.overrideWithValue(
            MonbooruHistory(history),
          ),
          forYouFeedbackStoreProvider.overrideWithValue(feedback),
        ],
      );
      await tester.pump();

      // a random sample of the library, its tags searched on the booru
      final asked = repos[_monbooru.id]!.pages;
      expect(asked, isNotEmpty);
      expect(asked.every((it) => it.random && it.query.isEmpty), isTrue);
      expect(find.text('cat_girl'), findsOneWidget);

      await tester.tap(find.byTooltip('Your feedback'));
      await tester.pumpAndSettle();
      Finder inSheet(String text) => find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(text),
      );
      expect(inSheet('Learned from 7 posts'), findsOneWidget);
      expect(
        inSheet('6 from your Monbooru library · 1 with a thumbs up'),
        findsOneWidget,
      );
    });

    testWidgets('the thumbs in a post show and change its rating', (
      tester,
    ) async {
      const post = Post(id: 3, serverId: 'Danbooru', tags: ['hat']);
      await pumpScreen(
        tester,
        const Scaffold(body: ForYouRating(post: post)),
        overrides: [forYouFeedbackStoreProvider.overrideWithValue(feedback)],
      );
      expect(find.byIcon(Icons.thumb_up_alt_outlined), findsOneWidget);
      expect(find.byIcon(Icons.thumb_down_alt_outlined), findsOneWidget);

      // Hive writes need real async
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Not interested'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(feedback.isHidden(post), isTrue);
      expect(find.byIcon(Icons.thumb_down_alt), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byIcon(Icons.thumb_up_alt_outlined));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      // a thumbs up takes the thumbs down back
      expect(feedback.isLiked(post), isTrue);
      expect(feedback.isHidden(post), isFalse);
      expect(find.byIcon(Icons.thumb_up_alt), findsOneWidget);
      expect(find.byIcon(Icons.thumb_down_alt_outlined), findsOneWidget);
    });
  });
}
