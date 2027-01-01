import 'dart:async';
import 'dart:ui';

import 'package:auto_route/auto_route.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/booru/post_headers_factory.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_verifier.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/settings/content_setting_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:boorusphere/presentation/screens/home/search_session.dart';
import 'package:boorusphere/presentation/screens/post/post_viewer.dart';
import 'package:boorusphere/presentation/utils/extensions/buildcontext.dart';
import 'package:boorusphere/presentation/utils/extensions/monbooru_error.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:boorusphere/presentation/utils/root_messenger.dart';
import 'package:boorusphere/presentation/widgets/notice_card.dart';
import 'package:boorusphere/presentation/widgets/timeline/timeline_controller.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

/// Posts sent to Monbooru on this device, newest first, with their result.
/// Sends without a good result are checked again when the page opens, with
/// the button or by pulling down ([MonbooruVerifier]), and can be sent
/// again.
@RoutePage()
class MonbooruHistoryPage extends HookConsumerWidget {
  const MonbooruHistoryPage({super.key, this.session});
  final SearchSession? session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(monbooruHistoryProvider);
    // Swiped away: hidden at once, before the store has caught up (a
    // dismissed item must leave the list in the same frame).
    final removed = useState(<String>{});
    final list = (entries.value ?? const <MonbooruHistoryEntry>[])
        .where((it) => !removed.value.contains(it.post.viewId))
        .toList();
    final scrollController = useMemoized(AutoScrollController.new);
    useEffect(() => scrollController.dispose, [scrollController]);
    final verifier = ref.watch(monbooruVerifierProvider);
    final checking = useState(false);
    // whether sends are under way or done changes what can be checked
    ref.watch(monbooruStatesProvider);

    /// Checks [entries]; if the user [asked], tells them what came of it.
    Future<void> check(
      Iterable<MonbooruHistoryEntry> entries, {
      bool asked = true,
    }) async {
      if (checking.value) return;
      checking.value = true;
      try {
        final result = await verifier.verify(entries, asked: asked);
        if (asked && context.mounted) _showResult(context, ref, result);
      } finally {
        if (context.mounted) checking.value = false;
      }
    }

    useEffect(() {
      unawaited(
        Future.microtask(() async {
          final store = ref.read(monbooruHistoryStoreProvider);
          // failed ones stay as they are unless the user wants to know
          final open = (await store.all()).where((it) => !it.isFailed);
          if (context.mounted) await check(open, asked: false);
        }),
      );
      return null;
    }, []);
    final t = context.t.monbooru.history;

    return ProviderScope(
      overrides: [
        searchSessionProvider.overrideWith(
          (ref) => session ?? const SearchSession(),
        ),
        timelineControllerProvider.overrideWith(
          (ref) => TimelineController(scrollController: scrollController),
        ),
      ],
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.title),
          actions: [
            if (checking.value)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (list.any(verifier.isOpen))
              IconButton(
                tooltip: t.check,
                icon: const Icon(Icons.fact_check_outlined),
                onPressed: () => check(list),
              ),
            if (list.any((it) => it.isSuccess))
              IconButton(
                tooltip: t.removeSuccessful,
                icon: const Icon(Icons.done_all),
                onPressed: ref
                    .read(monbooruHistoryStoreProvider)
                    .removeSuccessful,
              ),
            if (list.isNotEmpty)
              IconButton(
                tooltip: t.clear,
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () => _confirmClear(context, ref),
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => check(list),
          child: list.isEmpty
              ? ListView(
                  children: [
                    if (entries.hasValue)
                      Center(
                        child: NoticeCard(
                          icon: const Icon(Icons.cloud_upload_outlined),
                          margin: const EdgeInsets.all(32),
                          children: Text(t.placeholder),
                        ),
                      ),
                  ],
                )
              : ListView.builder(
                  controller: scrollController,
                  itemCount: list.length,
                  itemBuilder: (context, index) => AutoScrollTag(
                    key: ValueKey(list[index].post.viewId),
                    controller: scrollController,
                    index: index,
                    child: Dismissible(
                      key: ValueKey('dismiss-${list[index].post.viewId}'),
                      // only this entry; nothing is removed from Monbooru
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        color: context.colorScheme.error,
                        child: Icon(
                          Icons.delete_outline,
                          color: context.colorScheme.onError,
                        ),
                      ),
                      onDismissed: (_) {
                        final post = list[index].post;
                        removed.value = {...removed.value, post.viewId};
                        ref.read(monbooruHistoryStoreProvider).remove(post);
                      },
                      child: _Tile(
                        entry: list[index],
                        onCheck: verifier.isOpen(list[index])
                            ? () => check([list[index]])
                            : null,
                        onTap: () => PostViewer.open(
                          context,
                          index: index,
                          posts: [for (final it in list) it.post],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// Tells what came of a check, with a button to send again what isn't in
  /// Monbooru for sure.
  static void _showResult(
    BuildContext context,
    WidgetRef ref,
    MonbooruVerification result,
  ) {
    final queue = ref.read(monbooruQueueProvider);
    final servers = ref.read(serverStateProvider);
    final toResend = [for (final it in result.toResend) it.post];
    Future<void> resend() async {
      final report = await queue.sendAll(toResend, servers);
      showRootSnackBar(report.describe, duration: const Duration(seconds: 6));
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result.describe(context)),
          duration: const Duration(seconds: 8),
          // one with a button would stay until it is tapped
          persist: false,
          action: toResend.isEmpty
              ? null
              : SnackBarAction(
                  label: context.t.monbooru.history.resend,
                  onPressed: () => unawaited(resend()),
                ),
        ),
      );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final t = context.t.monbooru.history;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.clear),
        content: Text(t.clearHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.t.remove),
          ),
        ],
      ),
    );
    if (ok ?? false) await ref.read(monbooruHistoryStoreProvider).clear();
  }
}

class _Tile extends ConsumerWidget {
  const _Tile({
    required this.entry,
    required this.onTap,
    required this.onCheck,
  });

  final MonbooruHistoryEntry entry;
  final VoidCallback onTap;

  /// Checks whether the post is in Monbooru; null if that is known.
  final VoidCallback? onCheck;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.t.monbooru.history;
    final post = entry.post;
    final server = ref.watch(serverStateProvider).findById(post.serverId);
    final headers = ref.watch(postHeadersFactoryProvider(post));
    final blur = ref.watch(
      contentSettingStateProvider.select((it) => it.blurExplicit),
    );
    final states = ref.watch(monbooruStatesProvider);
    final busy = states[post.viewId]?.isBusy ?? false;
    final report = entry.report;

    final (icon, color) = switch (entry) {
      _ when busy || entry.isPending => (
        Icons.hourglass_top,
        context.colorScheme.onSurfaceVariant,
      ),
      _ when entry.isFailed => (Icons.error_outline, Colors.redAccent),
      _ when (report?.unconfirmed ?? false) => (
        Icons.help_outline,
        context.colorScheme.onSurfaceVariant,
      ),
      _ => (Icons.cloud_done, Colors.lightGreen),
    };
    final status = busy || report == null
        ? t.pending
        : report.describe(context);
    final time = DateFormat.yMd().add_Hm().format(entry.time);
    final title = post.title.isNotEmpty ? post.title : '#${post.id}';

    return ListTile(
      onTap: onTap,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 48,
          height: 48,
          child: post.previewFile.isEmpty
              ? const Icon(Icons.image_outlined)
              : ImageFiltered(
                  enabled: blur && post.rating.isExplicit,
                  imageFilter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: ExtendedImage.network(
                    post.previewFile,
                    headers: headers,
                    cache: true,
                    fit: BoxFit.cover,
                  ),
                ),
        ),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${server?.name ?? post.serverId} · $time\n$status',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 20),
          PopupMenuButton<_Action>(
            onSelected: (action) => _onAction(context, ref, action),
            itemBuilder: (context) => [
              if (onCheck != null)
                PopupMenuItem(value: _Action.check, child: Text(t.check)),
              PopupMenuItem(
                value: _Action.resend,
                enabled: !busy,
                child: Text(t.resend),
              ),
              PopupMenuItem(
                value: _Action.remove,
                child: Text(context.t.remove),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _Action action,
  ) async {
    switch (action) {
      case _Action.check:
        onCheck?.call();
      case _Action.resend:
        final messenger = ScaffoldMessenger.of(context);
        final sent = context.t.monbooru.sent;
        final error = await ref
            .read(monbooruQueueProvider)
            .send(
              entry.post,
              onReport: (report) => showRootSnackBar(report.describe),
            );
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Builder(
                builder: (c) => Text(error?.describe(c) ?? sent),
              ),
            ),
          );
      case _Action.remove:
        await ref.read(monbooruHistoryStoreProvider).remove(entry.post);
    }
  }
}

enum _Action { check, resend, remove }
