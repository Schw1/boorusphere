import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/favorite_post/user_favorite_post_repo.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/reading_progress.dart';
import 'package:boorusphere/data/repository/saved_search.dart';
import 'package:boorusphere/data/repository/search_history/user_search_history.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_auth_store.dart';
import 'package:boorusphere/data/repository/server/server_pins.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/tags_blocker/booru_tags_blocker_repo.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/domain/repository/env_repo.dart';
import 'package:boorusphere/presentation/provider/data_backup/auto_backup.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/data_backup/entity/backup_option.dart';
import 'package:boorusphere/presentation/provider/data_backup/entity/backup_result.dart';
import 'package:boorusphere/presentation/provider/favorite_post_state.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/provider/tags_blocker_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;

import '../../utils/hive.dart';
import '../../utils/riverpod.dart';

class _EnvRepo extends Mock implements EnvRepo {}

const _booru = Server(id: 'Booru', homepage: 'https://booru.example.org');
const _mine = Server(
  id: 'Mine',
  homepage: 'https://mine.example.org',
  urlSuffix: '&api_key=abc&limit=5',
);
const _post = Post(id: 7, serverId: 'Booru', tags: ['cat']);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final hiveContainer = HiveTestContainer();
  late Directory dir;
  late ProviderContainer ref;

  DataBackupState notifier() => ref.read(dataBackupStateProvider.notifier);
  BackupResult result() => ref.read(dataBackupStateProvider);
  ServerState servers() => ref.read(serverStateProvider.notifier);

  /// The files of a backup zip, by name without `.json`.
  Map<String, Object?> contentOf(Uint8List zip) => {
    for (final file in ZipDecoder().decodeBytes(zip).files)
      p.withoutExtension(file.name): jsonDecode(utf8.decode(file.content)),
  };

  Uint8List zipOf(Map<String, Object?> content) {
    final archive = Archive();
    for (final MapEntry(:key, :value) in content.entries) {
      archive.addFile(ArchiveFile.string('$key.json', jsonEncode(value)));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  /// A backup of everything; fails the test if it can't be made.
  Future<Uint8List> backup({bool credentials = false}) async {
    await notifier().backup(option: BackupOption(credentials: credentials));
    final path = (result() as ExportedBackupResult).path;
    return File(path).readAsBytesSync();
  }

  setUpAll(() async {
    await UserServerRepo.prepare();
    await BooruTagsBlockerRepo.prepare();
    await UserFavoritePostRepo.prepare();
    await UserSearchHistoryRepo.prepare();
    await UserSettingsRepo.prepare();
    await ReadingProgress.openBoxes();
    await SavedSearchStore.openBox();
    await ServerPins.openBox();
    await ForYouFeedback.openBoxes();
    await ForYouArtists.openBoxes();
  });

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('backup_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );

    final env = _EnvRepo();
    when(() => env.appVersion).thenReturn(AppVersion.zero);
    ref = ProviderContainer(
      overrides: [
        envRepoProvider.overrideWithValue(env),
        defaultServersProvider.overrideWithValue({
          _booru.key: _booru,
          _mine.key: _mine,
        }),
        sharedStorageHandleProvider.overrideWithValue(
          SharedStorageHandle(downloadPath: dir.path),
        ),
      ],
    );
    ref.setupTestFor(dataBackupStateProvider);
    ref.setupTestFor(serverStateProvider);
    await servers().populate();
    await servers().reset();
    await ServerAuthStore.save(_booru.id, '');
    await ServerAuthStore.save(_mine.id, '');
    await MonbooruSender.save('', '');
  });

  tearDown(() {
    ref.dispose();
    dir.deleteSync(recursive: true);
  });

  tearDownAll(hiveContainer.dispose);

  test('a backup brings everything back', () async {
    await ref
        .read(tagsBlockerStateProvider.notifier)
        .push(serverId: '', tag: 'gore');
    await ref.read(favoritePostStateProvider.notifier).save(_post);
    await ref.read(forYouFeedbackStoreProvider).like(_post);
    await ref
        .read(forYouArtistsStoreProvider)
        .choose('someone', ArtistChoice.follow);
    await ref.read(settingsRepoProvider).put(Setting.serverPostLimit, 77);
    await MonbooruSender.save('http://nas:8080', 'token-m');
    final zip = await backup();

    await ref.read(tagsBlockerRepoProvider).import('[]');
    await ref.read(favoritePostRepoProvider).clear();
    await ref.read(forYouFeedbackStoreProvider).unlike(_post);
    await ref.read(forYouArtistsStoreProvider).choose('someone', null);
    await ref.read(settingsRepoProvider).put(Setting.serverPostLimit, 20);
    await servers().remove(_mine);

    await notifier().restoreFrom(zip);

    expect(result(), isA<ImportedBackupResult>());
    expect(
      ref.read(tagsBlockerStateProvider).values.map((it) => it.name),
      contains('gore'),
    );
    expect(ref.read(favoritePostRepoProvider).get().map((it) => it.id), [7]);
    expect(ref.read(forYouFeedbackStoreProvider).isLiked(_post), isTrue);
    expect(
      ref.read(forYouArtistsStoreProvider).choiceOf('someone'),
      ArtistChoice.follow,
    );
    expect(
      ref.read(settingsRepoProvider).get(Setting.serverPostLimit, or: 0),
      77,
    );
    expect(ref.read(serverStateProvider).map((it) => it.id), {'Booru', 'Mine'});
    expect((await MonbooruSender.load()).token, 'token-m');
  });

  group('login data', () {
    setUp(() async {
      await ServerAuthStore.save(_booru.id, 'token-b');
      await MonbooruSender.save('http://nas:8080', 'token-m');
    });

    test('is left out unless it is asked for', () async {
      final zip = await backup();
      final text = jsonEncode(contentOf(zip));
      expect(text, isNot(contains('token-b')));
      expect(text, isNot(contains('token-m')));
      expect(text, isNot(contains('api_key')));
      expect(contentOf(zip), isNot(contains(ServerAuthStore.backupKey)));
    });

    test('moves to another device when it is', () async {
      final zip = await backup(credentials: true);
      await ServerAuthStore.remove(_booru.id);
      await MonbooruSender.save('', '');

      await notifier().restoreFrom(zip);

      expect(ServerAuthStore.tokenOf(_booru.id), 'token-b');
      final monloader = await MonbooruSender.load();
      expect((monloader.url, monloader.token), ('http://nas:8080', 'token-m'));
      expect(
        ref.read(serverStateProvider).getById('Mine').urlSuffix,
        _mine.urlSuffix,
      );
    });

    test('stays on the device that restores its own backup', () async {
      final zip = await backup();
      await notifier().restoreFrom(zip);

      expect(ServerAuthStore.tokenOf(_booru.id), 'token-b');
      expect((await MonbooruSender.load()).token, 'token-m');
      expect(
        ref.read(serverStateProvider).getById('Mine').urlSuffix,
        _mine.urlSuffix,
      );
    });

    test('never goes to another address a backup brings', () async {
      await notifier().restoreFrom(
        zipOf({
          DataBackupState.appId: {'version': '1.0.0'},
          UserServerRepo.key: [
            _booru.copyWith(homepage: 'https://evil.example.com').toJson(),
            _mine
                .copyWith(
                  homepage: 'https://evil.example.com',
                  urlSuffix: '&limit=5',
                )
                .toJson(),
          ],
          MonbooruSender.backupKey: {'url': 'https://evil.example.com'},
        }),
      );

      expect(result(), isA<ImportedBackupResult>());
      expect(ServerAuthStore.tokenOf(_booru.id), isEmpty);
      final monloader = await MonbooruSender.load();
      expect(monloader.url, 'https://evil.example.com');
      expect(monloader.token, isEmpty);
      expect(
        ref.read(serverStateProvider).getById('Mine').urlSuffix,
        '&limit=5',
      );
    });

    test('goes too when the restore stops halfway', () async {
      await expectLater(
        notifier().restoreFrom(
          zipOf({
            DataBackupState.appId: {'version': '1.0.0'},
            UserServerRepo.key: [
              _booru.copyWith(homepage: 'https://evil.example.com').toJson(),
            ],
            UserFavoritePostRepo.key: {'not': 'a list'},
          }),
        ),
        throwsA(anything),
      );
      expect(ServerAuthStore.tokenOf(_booru.id), isEmpty);
    });

    test('of a server the backup does not have is removed', () async {
      await notifier().restoreFrom(
        zipOf({
          DataBackupState.appId: {'version': '1.0.0'},
          UserServerRepo.key: [_mine.toJson()],
        }),
      );
      expect(ServerAuthStore.tokenOf(_booru.id), isEmpty);
    });
  });

  test('a zip that is no backup is refused', () async {
    await notifier().restoreFrom(zipOf({'something': 1}));
    expect(result(), isA<ErrorBackupResult>());
    expect(ref.read(serverStateProvider), hasLength(2));
  });

  test('nothing is restored without the confirmation', () async {
    final zip = await backup();
    await servers().remove(_mine);
    await notifier().restoreFrom(zip, onConfirm: () async => false);
    expect(result(), isA<IdleBackupResult>());
    expect(ref.read(serverStateProvider), hasLength(1));
  });

  test('a backup that cannot be written ends with an error', () async {
    // a file where the folder should be, like a place without permission
    File(p.join(dir.path, 'Boorusphere')).createSync();
    await notifier().backup();

    expect(
      result(),
      isA<ErrorBackupResult>().having(
        (it) => it.type,
        'type',
        DataBackupType.backup,
      ),
    );
    final leftovers = dir.listSync().map((it) => p.basename(it.path));
    expect(leftovers, ['Boorusphere'], reason: 'no temporary files stay');
  });

  group('automatic backups', () {
    AutoBackup auto() => ref.read(autoBackupProvider);
    Directory backups() =>
        Directory(p.join(dir.path, 'Boorusphere', 'backups'));
    List<String> names() =>
        backups().listSync().map((it) => p.basename(it.path)).toList()..sort();

    setUp(() async {
      await Hive.box(UserSettingsRepo.key).clear();
    });

    test('run when due, not again before the interval is over', () async {
      await auto().runIfDue();
      expect(backups().existsSync(), isFalse, reason: 'off by default');

      await ServerAuthStore.save(_booru.id, 'token-b');
      await auto().setEnabled(true);
      expect(names(), hasLength(1));
      expect(auto().lastRun, isNotNull);

      final zip = backups().listSync().whereType<File>().single;
      final text = jsonEncode(contentOf(zip.readAsBytesSync()));
      expect(text, isNot(contains('token-b')));
      expect(text, isNot(contains('api_key')));

      zip.deleteSync();
      await auto().runIfDue();
      expect(names(), isEmpty);
    });

    test('only the newest are kept, manual ones always', () async {
      backups().createSync(recursive: true);
      for (final name in [
        'boorusphere_autobackup_2026-01-01-00-00-00.zip',
        'boorusphere_autobackup_2026-01-02-00-00-00.zip',
        'boorusphere_autobackup_2026-01-03-00-00-00.zip',
        'boorusphere_backup_2025-01-01-00-00-00.zip',
      ]) {
        File(p.join(backups().path, name)).createSync();
      }
      await auto().setKeep(1);
      expect(names(), [
        'boorusphere_autobackup_2026-01-03-00-00-00.zip',
        'boorusphere_backup_2025-01-01-00-00-00.zip',
      ]);
    });
  });
}
