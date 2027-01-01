import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_auth_store.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../utils/fake_data.dart';
import '../../utils/hive.dart';
import '../../utils/riverpod.dart';

void main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hiveContainer = HiveTestContainer();

  Map<String, Server> mapDefaultServers() {
    return Map.fromEntries(
      getDefaultServerData().map((it) => MapEntry(it.key, it)),
    );
  }

  group('server data', () {
    final ref = ProviderContainer(
      overrides: [
        defaultServersProvider.overrideWithValue(mapDefaultServers()),
      ],
    );

    notifier() => ref.read(serverStateProvider.notifier);
    state() => ref.read(serverStateProvider);

    setUpAll(() async {
      await UserServerRepo.prepare();
      await UserSettingsRepo.prepare();

      ref.setupTestFor(serverStateProvider);
      await notifier().populate();
    });

    tearDownAll(() async {
      await hiveContainer.dispose();
      ref.dispose();
    });

    test('get', () async {
      expect(state().getById('Yandere').homepage, 'https://yande.re');
      expect(state().getById('deez'), state().first);
      expect(state().getById('deez', or: Server.empty), Server.empty);
    });

    test('add', () async {
      final foo = state()
          .getById('Konachan')
          .copyWith(id: 'FooBooru', homepage: 'https://foobooru.id');
      await notifier().add(foo);

      expect(state().getById('FooBooru').homepage, 'https://foobooru.id');
    });

    test('edit', () async {
      final orig = state().getById('Yandere');
      await notifier().edit(orig, orig.copyWith(alias: 'Yande.re'));

      expect(state().getById('Yandere').name, 'Yande.re');
    });

    test('remove', () async {
      final server = state().getById('Yandere');
      await notifier().remove(server);

      expect(state().getById('Yandere', or: Server.empty), Server.empty);
    });

    test('removeAll', () async {
      Future<void> removeAll() async {
        for (var server in state()) {
          await notifier().remove(server);
        }
      }

      expect(
        removeAll,
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'desc',
            contains('Last server'),
          ),
        ),
      );
    });

    test('reset', () async {
      await notifier().reset();

      expect(state().getById('Yandere').name, 'Yandere');
    });

    test('reset removes tokens of added and changed servers', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final yandere = state().getById('Yandere');
      await notifier().edit(
        yandere,
        yandere.copyWith(homepage: 'https://mine.example.org'),
      );
      await notifier().add(
        const Server(id: 'Added', homepage: 'https://added.example.org'),
      );
      for (final id in ['Yandere', 'Added', 'Konachan']) {
        await ServerAuthStore.save(id, 'token');
      }
      await notifier().reset();

      expect(ServerAuthStore.tokenOf('Yandere'), isEmpty);
      expect(ServerAuthStore.tokenOf('Added'), isEmpty);
      // still the same server
      expect(ServerAuthStore.tokenOf('Konachan'), 'token');
    });
  });
}
