import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/data/repository/favorite_post/entity/favorite_post.dart';
import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/repository/downloads_repo.dart';
import 'package:boorusphere/domain/repository/favorite_post_repo.dart';
import 'package:boorusphere/domain/repository/settings_repo.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

/// Shows [child] as a screen of the app: English texts, a ProviderScope
/// with [overrides], Material theme.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  await LocaleSettings.setLocale(AppLocale.en);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      retry: (_, _) => null,
      child: TranslationProvider(child: MaterialApp(home: child)),
    ),
  );
  await tester.pump();
}

/// Favorites of [posts], saved at [savedAt].
class FakeFavoritesRepo extends Fake implements FavoritePostRepo {
  FakeFavoritesRepo([this.posts = const [], this.savedAt]);

  final List<Post> posts;
  final DateTime? savedAt;

  @override
  Iterable<Post> get() => posts;

  @override
  Iterable<FavoritePost> getEntries() => [
    for (final post in posts)
      FavoritePost(post: post, timestamp: savedAt?.millisecondsSinceEpoch ?? 0),
  ];
}

/// Finished downloads of [posts].
class FakeDownloadsRepo extends Fake implements DownloadsRepo {
  FakeDownloadsRepo([this.posts = const []]);

  final List<Post> posts;

  @override
  Iterable<DownloadEntry> getEntries() => [
    for (final post in posts) DownloadEntry(id: '${post.id}', post: post),
  ];

  @override
  Iterable<DownloadProgress> getProgresses() => [
    for (final post in posts)
      DownloadProgress(
        id: '${post.id}',
        status: DownloadStatus.downloaded,
        progress: 100,
      ),
  ];
}

/// Settings kept in memory instead of Hive.
class FakeSettingsRepo implements SettingsRepo {
  final values = <String, Object?>{};

  @override
  T get<T>(Setting key, {required T or}) => (values[key.name] as T?) ?? or;

  @override
  Future<void> put<T>(Setting key, T value) async => values[key.name] = value;

  @override
  Future<void> import(String src) async {}

  @override
  Future<BackupItem> export() async => BackupItem('settings', values);
}
