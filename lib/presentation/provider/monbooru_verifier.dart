import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_queue.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/server_data_state.dart';
import 'package:boorusphere/presentation/provider/stores.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

final monbooruVerifierProvider = Provider<MonbooruVerifier>(
  (ref) => MonbooruVerifier(
    queue: ref.watch(monbooruQueueProvider),
    history: ref.watch(monbooruHistoryStoreProvider),
    servers: () => ref.read(serverStateProvider),
  ),
);

/// What a check of sends came to, by where the posts are.
class MonbooruVerification {
  const MonbooruVerification({
    this.present = 0,
    this.running = 0,
    this.missing = const [],
    this.unclear = const [],
  });

  /// In Monbooru.
  final int present;

  /// monloader is still working on them.
  final int running;

  /// Not in Monbooru, or monloader couldn't add them.
  final List<MonbooruHistoryEntry> missing;

  /// Neither Monbooru nor monloader could tell.
  final List<MonbooruHistoryEntry> unclear;

  /// Sending these again settles it: monloader skips what is there already.
  List<MonbooruHistoryEntry> get toResend => [...missing, ...unclear];
}

/// Finds out whether sends of the history without a good result made it into
/// Monbooru after all, e.g. because the app was closed before monloader was
/// done: looks for the file in Monbooru, and asks monloader for the job.
class MonbooruVerifier {
  MonbooruVerifier({
    required this.queue,
    required this.history,
    required this.servers,
    this.fetchJob = MonbooruSender.fetchJob,
  });

  final MonbooruQueue queue;
  final MonbooruHistory history;
  final Iterable<Server> Function() servers;
  final Future<MonbooruJobLookup> Function(int id) fetchJob;

  /// A post sent less than this ago may just not be there yet.
  static const _settled = Duration(minutes: 5);

  /// Whether [verify] has anything to find out about [entry].
  bool isOpen(MonbooruHistoryEntry entry) =>
      !entry.isSuccess && !queue.stateOf(entry.post).isBusy;

  /// Checks those of [entries] that are open. What was found goes into the
  /// history; that a post is missing only if the user [asked], as it takes
  /// the place of what was known before.
  Future<MonbooruVerification> verify(
    Iterable<MonbooruHistoryEntry> entries, {
    bool asked = false,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now();
    // One that can't be reached isn't asked again: each try would take
    // until its time limit.
    var canAskMonbooru = true;
    var canAskMonloader = true;
    var present = 0;
    var running = 0;
    final missing = <MonbooruHistoryEntry>[];
    final unclear = <MonbooruHistoryEntry>[];

    for (final entry in entries.where(isOpen).toList()) {
      bool? found;
      if (canAskMonbooru) {
        final presence = await queue.checkNow(entry.post, servers());
        found = presence.found;
        canAskMonbooru = !presence.unreachable;
      }
      if (found ?? false) {
        present++;
        await _record(entry, MonbooruOutcome.present);
        continue;
      }

      if (entry.canLookUp && canAskMonloader) {
        final lookup = await fetchJob(entry.jobId);
        canAskMonloader = !lookup.noRead && !lookup.unreachable;
        final job = lookup.job;
        if (job != null && !job.isFinished) {
          running++;
          continue;
        }
        if (job != null) {
          await _record(entry, job.outcome, jobError: job.error);
          job.outcome.isInMonbooru ? present++ : missing.add(entry);
          continue;
        }
      }

      if (found == null || time.difference(entry.time) < _settled) {
        unclear.add(entry);
        continue;
      }
      missing.add(entry);
      // why it failed says more than that it is missing
      if (asked && !entry.isFailed) {
        await _record(entry, MonbooruOutcome.missing);
      }
    }
    return MonbooruVerification(
      present: present,
      running: running,
      missing: missing,
      unclear: unclear,
    );
  }

  Future<void> _record(
    MonbooruHistoryEntry entry,
    MonbooruOutcome outcome, {
    String jobError = '',
  }) => history.recordSafely(
    entry.post,
    MonbooruSendReport(outcome: outcome, jobError: jobError),
    entry.jobId,
    isResult: true,
  );
}
