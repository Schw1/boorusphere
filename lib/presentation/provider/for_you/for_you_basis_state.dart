import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/nhentai_json_parser.dart';
import 'package:boorusphere/data/repository/for_you_basis.dart';
import 'package:boorusphere/data/repository/monbooru_library.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/download/download_state.dart';
import 'package:boorusphere/presentation/provider/for_you/feed_searcher.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final forYouBasisProvider = NotifierProvider<ForYouBasisState, ForYouBasis>(
  ForYouBasisState.new,
);

/// Collects what the "For you" page learns from. The state is what was
/// collected last.
class ForYouBasisState extends Notifier<ForYouBasis> {
  /// With fewer posts of a server, other servers' posts count for it.
  static const _minSameServer = 5;

  @override
  ForYouBasis build() => ForYouBasis.none;

  static DateTime? _timeOf(int milliseconds) => milliseconds > 0
      ? DateTime.fromMillisecondsSinceEpoch(milliseconds)
      : null;

  Future<ForYouBasis>? _loading;

  /// Collects it anew; asked for again meanwhile, it is the same one.
  Future<ForYouBasis> load() =>
      _loading ??= _collect().whenComplete(() => _loading = null);

  Future<ForYouBasis> _collect() async {
    final servers = ref.read(feedSearcherProvider).servers;
    final (here, library) = await (
      _collectHere(),
      MonbooruLibrary.sample(
        servers.where(MonbooruJsonParser.isMonbooru).toList(),
        rating: ref.read(serverSettingStateProvider).searchRating,
        fetch: (server, option, page) =>
            ref.read(imageboardRepoProvider(server)).getPage(option, page),
      ),
    ).wait;
    return state = here.withLibrary(library);
  }

  /// What was collected last, or if nothing was yet, what is on this device:
  /// without asking Monbooru, which may take a while.
  Future<ForYouBasis> known() async =>
      identical(state, ForYouBasis.none) ? await _collectHere() : state;

  Future<ForYouBasis> _collectHere() async {
    final history = await ref.read(monbooruHistoryStoreProvider).all();
    final progresses = {
      for (final it in ref.read(downloadProgressStateProvider)) it.id: it,
    };
    return ForYouBasis(
      favorites: [
        for (final it in ref.read(favoritePostRepoProvider).getEntries())
          (post: it.post, at: _timeOf(it.timestamp)),
      ],
      sent: [for (final it in history) (post: it.post, at: it.time)],
      liked: [
        for (final (:post, :time)
            in ref.read(forYouFeedbackStoreProvider).likedPosts())
          (post: post, at: _timeOf(time)),
      ],
      downloads: [
        for (final it
            in ref.read(downloadEntryStateProvider).whereNotReserved())
          if (progresses[it.id] case final progress?
              when progress.status.isDownloaded)
            (post: it.post, at: _timeOf(progress.timestamp)),
      ],
    );
  }

  /// The part of the state that counts for a feed of [server], or of all
  /// boorus if null.
  ForYouBasis of(Server? server) {
    final searcher = ref.read(feedSearcherProvider);
    final bool Function(Post post) counts;
    if (server == null) {
      counts = (it) => !searcher.isNhentaiPost(it);
    } else if (NhentaiJsonParser.isNhentai(server)) {
      counts = searcher.isNhentaiPost;
    } else {
      // the Monbooru library goes with every booru
      bool same(Post it) =>
          it.serverId == server.id || searcher.isMonbooruPost(it);
      counts = state.posts.where(same).length >= _minSameServer
          ? same
          : (it) => !searcher.isNhentaiPost(it);
    }
    return state.where(counts);
  }
}
