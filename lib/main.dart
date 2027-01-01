import 'package:boorusphere/data/app_storage.dart';
import 'package:boorusphere/data/provider.dart';
import 'package:boorusphere/data/repository/app_state/current_app_state_repo.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_entry.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_progress.dart';
import 'package:boorusphere/data/repository/downloads/entity/download_status.dart';
import 'package:boorusphere/data/repository/downloads/user_download_repo.dart';
import 'package:boorusphere/data/repository/favorite_post/entity/favorite_post.dart';
import 'package:boorusphere/data/repository/favorite_post/user_favorite_post_repo.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:boorusphere/data/repository/for_you_seen.dart';
import 'package:boorusphere/data/repository/for_you_snapshots.dart';
import 'package:boorusphere/data/repository/for_you_sources.dart';
import 'package:boorusphere/data/repository/reading_progress.dart';
import 'package:boorusphere/data/repository/saved_search.dart';
import 'package:boorusphere/data/repository/search_history/entity/search_history.dart';
import 'package:boorusphere/data/repository/search_history/user_search_history.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_pins.dart';
import 'package:boorusphere/data/repository/server/user_server_repo.dart';
import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/data/repository/tags_blocker/booru_tags_blocker_repo.dart';
import 'package:boorusphere/data/repository/tags_blocker/entity/booru_tag.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/boorusphere.dart';
import 'package:boorusphere/presentation/i18n/helper.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:boorusphere/presentation/provider/settings/entity/download_quality.dart';
import 'package:boorusphere/presentation/provider/shared_storage_handle.dart';
import 'package:boorusphere/presentation/utils/device_workarounds.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:media_kit/media_kit.dart';

void main() async {
  setupLogger();
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Hive boxes and cookies out of the Documents folder the Files app shows.
  final storage = await AppStorage.prepare();
  await Hive.initFlutter(storage.hivePath);

  Hive.registerAdapter(ServerAdapter());
  Hive.registerAdapter(BooruTagAdapter());
  Hive.registerAdapter(SearchHistoryAdapter());
  Hive.registerAdapter(PostAdapter());
  Hive.registerAdapter(DownloadEntryAdapter());
  Hive.registerAdapter(FavoritePostAdapter());
  Hive.registerAdapter(BooruRatingAdapter());
  Hive.registerAdapter(DownloadQualityAdapter());
  Hive.registerAdapter(DownloadStatusAdapter());
  Hive.registerAdapter(DownloadProgressAdapter());

  await Future.wait([
    UserServerRepo.prepare(),
    BooruTagsBlockerRepo.prepare(),
    UserFavoritePostRepo.prepare(),
    UserSearchHistoryRepo.prepare(),
    UserSettingsRepo.prepare(),
    UserDownloadsRepo.prepare(),
    CurrentAppStateRepo.prepare(),
    ReadingProgress.openBoxes(),
    SavedSearchStore.openBox(),
    MonbooruHistory.openBox(),
    ServerPins.openBox(),
    ForYouFeedback.openBoxes(),
    ForYouSeen.openBox(),
    ForYouSources.openBox(),
    ForYouArtists.openBoxes(),
    ForYouSnapshots.openBox(),
  ]);

  // Moves a monloader token from older versions out of Hive into the Keychain.
  await MonbooruSender.migrate();

  LocaleHelper.setupPluralResolver();
  DeviceWorkarounds.apply();

  runApp(
    ProviderScope(
      // Riverpod 3 retries failing providers automatically; keep the 2.x
      // behavior (errors surface right away, e.g. a booru being offline).
      retry: (retryCount, error) => null,
      overrides: [
        sharedStorageHandleProvider.overrideWithValue(
          await provideSharedStorageHandle(),
        ),
        cookieJarProvider.overrideWithValue(
          provideCookieJar(storage.cookiePath),
        ),
        defaultServersProvider.overrideWithValue(await provideDefaultServers()),
        envRepoProvider.overrideWithValue(await provideEnvRepo()),
      ],
      child: TranslationProvider(child: const Boorusphere()),
    ),
  );
}
