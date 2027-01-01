import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/for_you/for_you_feed.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The server chosen for "For you": its id, [ForYouFeed.all], or '' to go
/// with the current one.
final forYouServerProvider = NotifierProvider<ForYouServer, String>(
  ForYouServer.new,
);

class ForYouServer extends Notifier<String> {
  @override
  String build() =>
      ref.watch(settingsRepoProvider).get(Setting.forYouServer, or: '');

  Future<void> choose(String id) async {
    state = id;
    await ref.read(settingsRepoProvider).put(Setting.forYouServer, id);
  }
}

/// The target of the feeds ([ForYouFeed.target]) when "For you" is opened
/// from the server with the given id.
final forYouTargetProvider = Provider.autoDispose.family<String, String>((
  ref,
  currentServerId,
) {
  final choice = ref.watch(forYouServerProvider);
  if (choice == ForYouFeed.all) return choice;
  final servers = ref.watch(serverStateProvider);
  // a chosen server may have been removed since
  return servers.getById(servers.findById(choice)?.id ?? currentServerId).id;
});
