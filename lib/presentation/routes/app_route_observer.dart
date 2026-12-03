import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/provider/settings/server_setting_state.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class AppRouteObserver extends AutoRouterObserver {
  AppRouteObserver(this.ref);

  final WidgetRef ref;

  SearchSession? _getSession(Route? route) {
    dynamic args = route?.settings.arguments;
    try {
      return args.session;
    } catch (_) {
      // Not every route's arguments have a session; that is expected.
      return null;
    }
  }

  void _setLastActiveServer(String id) {
    final lastActive = ref.read(serverSettingStateProvider).lastActiveId;
    if (id.isEmpty || lastActive == id) return;

    ref.read(serverSettingStateProvider.notifier).setLastActiveId(id);
  }

  /// The server of the search shown by [route] becomes the last active.
  void _rememberServerOf(Route? route) {
    final session = _getSession(route);
    if (session == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _setLastActiveServer(session.serverId);
    });
  }

  @override
  void didPush(Route route, Route? previousRoute) => _rememberServerOf(route);

  @override
  void didPop(Route route, Route? previousRoute) =>
      _rememberServerOf(previousRoute);
}
