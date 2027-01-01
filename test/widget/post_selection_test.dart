import 'dart:async';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/monbooru_queue.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/utils/root_messenger.dart';
import 'package:boorusphere/presentation/widgets/timeline/post_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _Servers extends ServerState {
  @override
  Iterable<Server> build() => const [
    Server(id: 'D', homepage: 'https://d.example.org'),
  ];
}

void main() {
  testWidgets('sending does not hold up the next selection', (tester) async {
    await LocaleSettings.setLocale(AppLocale.en);
    final jobs = Completer<MonbooruJobLookup>();
    final queue = MonbooruQueue(
      sender: (_) async => const MonbooruSendResult.queued(7),
      jobFetcher: (_) => jobs.future,
      tokenOf: (_) => '',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverStateProvider.overrideWith(_Servers.new),
          monbooruQueueProvider.overrideWithValue(queue),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            scaffoldMessengerKey: rootMessengerKey,
            home: Scaffold(
              body: PostSelectionScope(
                posts: () => const [],
                child: Builder(
                  builder: (context) => ListView(
                    padding: const EdgeInsets.only(top: 100),
                    children: [
                      for (var id = 1; id <= 3; id++)
                        TextButton(
                          onPressed: () => PostSelection.of(
                            context,
                          )?.toggle(Post(id: id, serverId: 'D')),
                          child: Text('post $id'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('post 1'));
    await tester.tap(find.text('post 2'));
    await tester.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Send to Monbooru'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // monloader isn't done, but the bar is gone and can come back
    expect(find.textContaining('selected'), findsNothing);
    expect(find.text('Sending 2 posts to Monbooru…'), findsOneWidget);
    await tester.tap(find.text('post 3'));
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    jobs.complete(
      const MonbooruJobLookup.found(
        MonbooruJob(id: 7, status: 'succeeded', created: 1),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('2 added'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
  });
}
