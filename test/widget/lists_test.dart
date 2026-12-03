import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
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

class _NoFavorites extends FavoritePostState {
  @override
  Iterable<Post> build() => const [];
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
      List<MonbooruHistoryEntry> entries,
    ) => pumpScreen(
      tester,
      const MonbooruHistoryPage(),
      overrides: [
        serverStateProvider.overrideWith(_Servers.new),
        envRepoProvider.overrideWithValue(FakeEnvRepo()),
        settingsRepoProvider.overrideWithValue(FakeSettingsRepo()),
        monbooruHistoryStoreProvider.overrideWithValue(MonbooruHistory(box)),
        monbooruHistoryProvider.overrideWith((ref) async => entries),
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

    setUpAll(() async {
      Hive.init(Directory.systemTemp.createTempSync('for_you_page').path);
      await ForYouFeedback.openBoxes();
      feedback = ForYouFeedback.fromOpenBoxes();
      // set up front: writes to Hive don't finish inside a widget test
      await feedback.setTag('cat_ears', ForYouTagChoice.more);
      await feedback.setTag('glasses', ForYouTagChoice.less);
      await feedback.setTag('scarf', ForYouTagChoice.never);
      await feedback.hide(const [Post(id: 1, serverId: 'Danbooru')]);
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
          favoritePostStateProvider.overrideWith(_NoFavorites.new),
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
      expect(inSheet('More like this'), findsOneWidget);
      expect(inSheet('cat_ears'), findsOneWidget);
      expect(inSheet('Less of this'), findsOneWidget);
      expect(inSheet('glasses'), findsOneWidget);
      expect(inSheet('Never shown'), findsOneWidget);
      expect(inSheet('scarf'), findsOneWidget);
      expect(inSheet('1 post with a thumbs up'), findsOneWidget);
      expect(inSheet('1 post marked as not interesting'), findsOneWidget);
      expect(inSheet('Show again'), findsOneWidget);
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
