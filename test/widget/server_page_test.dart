import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/screens/server/server_page.dart';
import 'package:boorusphere/presentation/widgets/favicon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../presentation/state/app_version_test.dart';
import '../utils/widget.dart';

class _Servers extends ServerState {
  static final removed = <String>[];

  @override
  Iterable<Server> build() => const [
    Server(id: 'First', homepage: 'http://192.168.0.1'),
    Server(id: 'Second', homepage: 'http://192.168.0.2'),
  ];

  @override
  Future<void> remove(Server data) async => removed.add(data.id);
}

void main() {
  testWidgets('removing a server asks first', (tester) async {
    _Servers.removed.clear();
    await pumpScreen(
      tester,
      const ServerPage(),
      overrides: [
        serverStateProvider.overrideWith(_Servers.new),
        envRepoProvider.overrideWithValue(FakeEnvRepo()),
        settingsRepoProvider.overrideWithValue(FakeSettingsRepo()),
      ],
    );
    expect(find.byType(Favicon), findsNWidgets(2));

    Future<void> remove() async {
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Second'),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      // not pumpAndSettle: the icons may keep loading
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Remove'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Remove server?'), findsOneWidget);
    }

    await remove();
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_Servers.removed, isEmpty);

    await remove();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Remove'));
    await tester.pump();
    expect(_Servers.removed, ['Second']);
  });
}
