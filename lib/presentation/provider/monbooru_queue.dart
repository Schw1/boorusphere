import 'dart:async';

import 'package:boorusphere/constant/app.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/data/repository/server/server_auth_store.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Where a post stands with Monbooru, as shown on its send button.
enum MonbooruPostStatus {
  /// Not checked, or no Monbooru server to check against.
  unknown,

  /// Found in Monbooru by its file md5.
  present,

  /// Being handed to monloader.
  sending,

  /// Accepted by monloader, waiting for the job to finish.
  queued,

  /// Job finished: the file was added (or was already there).
  done,

  /// Sending or the job failed.
  failed,
}

class MonbooruPostState {
  const MonbooruPostState(this.status, {this.outcome, this.error});

  static const unknown = MonbooruPostState(MonbooruPostStatus.unknown);

  final MonbooruPostStatus status;
  final MonbooruOutcome? outcome;
  final MonbooruError? error;

  bool get isBusy =>
      status == MonbooruPostStatus.sending ||
      status == MonbooruPostStatus.queued;

  bool get isInMonbooru =>
      status == MonbooruPostStatus.present ||
      (status == MonbooruPostStatus.done && (outcome?.isInMonbooru ?? false));
}

/// Outcome of one send, reported when its job has finished (or polling gave
/// up).
class MonbooruSendReport {
  const MonbooruSendReport({
    this.outcome,
    this.error,
    this.jobError = '',
    this.unconfirmed = false,
  });

  final MonbooruOutcome? outcome;

  /// Sending itself failed (not configured, unreachable, bad token, …).
  final MonbooruError? error;

  /// Reason given by monloader for a failed job.
  final String jobError;

  /// Queued, but the result is unknown (token without `read` scope, or the
  /// job did not finish in time).
  final bool unconfirmed;

  /// Sending failed, or monloader could not add the post.
  bool get isFailure => error != null || (outcome?.isFailure ?? false);
}

/// Summary of a batch send.
class MonbooruBatchReport {
  const MonbooruBatchReport({
    this.added = 0,
    this.duplicate = 0,
    this.skipped = 0,
    this.failed = 0,
    this.unconfirmed = 0,
    this.alreadyThere = 0,
    this.error,
  });

  final int added;
  final int duplicate;
  final int skipped;
  final int failed;
  final int unconfirmed;

  /// Left out because the duplicate check found them in Monbooru.
  final int alreadyThere;

  /// First sending error, e.g. monloader not set up.
  final MonbooruError? error;
}

/// Keeps a send in the history ([MonbooruHistory]); `report` null = sent,
/// result pending.
typedef MonbooruRecorder =
    Future<void> Function(
      Post post,
      MonbooruSendReport? report,
      int jobId, {
      bool isResult,
    });

/// Whether a post is in Monbooru: whether the post was [found] (null: can't
/// be told), and whether that is because Monbooru couldn't be reached.
typedef MonbooruPresence = ({bool? found, bool unreachable});

const MonbooruPresence _unknown = (found: null, unreachable: false);

/// Sends posts to monloader, follows the jobs and checks for duplicates.
///
/// Lives for the whole app session; widgets listen to [states].
class MonbooruQueue {
  MonbooruQueue({
    Duration pollInterval = const Duration(seconds: 2),
    Duration pollTimeout = const Duration(minutes: 3),
    Future<MonbooruSendResult> Function(Post post)? sender,
    Future<MonbooruJobLookup> Function(int id)? jobFetcher,
    String Function(String serverId)? tokenOf,
    Dio? client,
    MonbooruRecorder? recorder,
  }) : _pollInterval = pollInterval,
       _record = recorder ?? _noRecord,
       _tokenOf = tokenOf ?? ServerAuthStore.tokenOf,
       _pollTimeout = pollTimeout,
       _send = sender ?? MonbooruSender.send,
       _fetchJob = jobFetcher ?? MonbooruSender.fetchJob,
       _client = client;

  /// Without a recorder (tests), sends are not kept in a history.
  static Future<void> _noRecord(
    Post post,
    MonbooruSendReport? report,
    int jobId, {
    bool isResult = false,
  }) async {}

  final Duration _pollInterval;
  final Duration _pollTimeout;
  final Future<MonbooruSendResult> Function(Post post) _send;
  final Future<MonbooruJobLookup> Function(int id) _fetchJob;
  final String Function(String serverId) _tokenOf;
  final MonbooruRecorder _record;
  Dio? _client;

  /// Per post ([Post.viewId]).
  final states = ValueNotifier<Map<String, MonbooruPostState>>(const {});

  /// md5 -> found in Monbooru. Only positive results are kept for good;
  /// misses are re-checked after a while because they may be added later.
  final Map<String, bool> _present = {};
  final Map<String, DateTime> _missCheckedAt = {};
  final Map<String, Future<MonbooruPresence>> _checking = {};

  static const _missTtl = Duration(minutes: 10);

  MonbooruPostState stateOf(Post post) =>
      states.value[post.viewId] ?? MonbooruPostState.unknown;

  void _set(Post post, MonbooruPostState state) {
    states.value = {...states.value, post.viewId: state};
  }

  /// The Monbooru server the duplicate check runs against: the first
  /// Monbooru server that has a token.
  Server? lookupServer(Iterable<Server> servers) {
    for (final server in servers) {
      if (MonbooruJsonParser.isMonbooru(server) &&
          _tokenOf(server.id).isNotEmpty) {
        return server;
      }
    }
    return null;
  }

  /// Whether [post] is already in Monbooru: true/false, or null when it
  /// can't be told (no Monbooru server, no md5, request failed).
  Future<bool?> check(Post post, Iterable<Server> servers) async =>
      (await _check(post, servers)).found;

  /// Like [check], but asks again even if it was asked lately, and tells
  /// when Monbooru can't be reached.
  Future<MonbooruPresence> checkNow(Post post, Iterable<Server> servers) async {
    _missCheckedAt.remove(post.fileMd5);
    final presence = await _check(post, servers);
    if (presence.found ?? false) {
      _set(post, const MonbooruPostState(MonbooruPostStatus.present));
    }
    return presence;
  }

  Future<MonbooruPresence> _check(Post post, Iterable<Server> servers) async {
    final md5 = post.fileMd5;
    if (md5.isEmpty) return _unknown;
    if (_present[md5] ?? false) {
      _markPresent(post);
      return (found: true, unreachable: false);
    }
    final missAt = _missCheckedAt[md5];
    if (missAt != null && DateTime.now().difference(missAt) < _missTtl) {
      return (found: false, unreachable: false);
    }
    final server = lookupServer(servers);
    if (server == null) return _unknown;

    final lookup = await (_checking[md5] ??= _query(server, md5));
    unawaited(_checking.remove(md5));
    if (lookup.found ?? false) {
      _present[md5] = true;
      _markPresent(post);
    } else if (lookup.found == false) {
      _missCheckedAt[md5] = DateTime.now();
    }
    return lookup;
  }

  void _markPresent(Post post) {
    final current = stateOf(post);
    if (current.status == MonbooruPostStatus.unknown) {
      _set(post, const MonbooruPostState(MonbooruPostStatus.present));
    }
  }

  Future<MonbooruPresence> _query(Server server, String md5) async {
    final api = server.apiBase;
    final gallery = MonbooruJsonParser.galleryOf(server);
    final url = '$api/api/v1/images/search';
    try {
      final res =
          await (_client ??= Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              validateStatus: (_) => true,
            ),
          )).get(
            url,
            queryParameters: {'q': 'md5:$md5', 'limit': 1, 'gallery': ?gallery},
            options: Options(
              headers: {
                'Accept': 'application/json',
                'User-Agent': kUserAgent,
                ...ServerAuthStore.headersFor(
                  server,
                  url,
                  token: _tokenOf(server.id),
                ),
              },
            ),
          );
      final data = res.data;
      if (res.statusCode != 200 || data is! Map) return _unknown;
      final total = data['total'];
      final results = data['results'];
      return (
        found: total is int ? total > 0 : results is List && results.isNotEmpty,
        unreachable: false,
      );
    } catch (e) {
      debugPrint('MonbooruQueue._query: $e');
      return (found: null, unreachable: e is DioException);
    }
  }

  /// Sends one post. [onReport] is called once the job has finished or the
  /// app stopped waiting for it.
  Future<MonbooruError?> send(
    Post post, {
    void Function(MonbooruSendReport report)? onReport,
  }) async {
    _set(post, const MonbooruPostState(MonbooruPostStatus.sending));
    final result = await _send(post);
    final error = result.error;
    if (error != null) {
      _set(post, MonbooruPostState(MonbooruPostStatus.failed, error: error));
      final report = MonbooruSendReport(error: error);
      unawaited(_record(post, report, 0));
      onReport?.call(report);
      return error;
    }
    _set(post, const MonbooruPostState(MonbooruPostStatus.queued));
    final jobId = result.jobId ?? 0;
    unawaited(_record(post, null, jobId));
    unawaited(
      _follow(post, jobId).then((report) {
        unawaited(_record(post, report, jobId, isResult: true));
        onReport?.call(report);
      }),
    );
    return null;
  }

  Future<MonbooruSendReport> _follow(Post post, int jobId) async {
    if (jobId <= 0) {
      _set(post, const MonbooruPostState(MonbooruPostStatus.done));
      return const MonbooruSendReport(unconfirmed: true);
    }
    final deadline = DateTime.now().add(_pollTimeout);
    var errors = 0;
    var last = false;
    while (!last) {
      await Future<void>.delayed(_pollInterval);
      // Time also passes while the app is in the background: ask once more
      // after that, the job is probably done by then.
      last = !DateTime.now().isBefore(deadline);
      final lookup = await _fetchJob(jobId);
      if (lookup.noRead) {
        _set(post, const MonbooruPostState(MonbooruPostStatus.done));
        return const MonbooruSendReport(unconfirmed: true);
      }
      final job = lookup.job;
      if (job == null) {
        // A few failed polls in a row: stop asking.
        if (++errors >= 5) break;
        continue;
      }
      errors = 0;
      if (!job.isFinished) continue;

      final outcome = job.outcome;
      if (outcome.isInMonbooru) {
        final md5 = post.fileMd5;
        if (md5.isNotEmpty) _present[md5] = true;
      }
      _set(
        post,
        MonbooruPostState(
          outcome == MonbooruOutcome.failed
              ? MonbooruPostStatus.failed
              : MonbooruPostStatus.done,
          outcome: outcome,
        ),
      );
      return MonbooruSendReport(outcome: outcome, jobError: job.error);
    }
    _set(post, const MonbooruPostState(MonbooruPostStatus.done));
    return const MonbooruSendReport(unconfirmed: true);
  }

  /// Sends [posts], leaving out those the duplicate check finds in
  /// Monbooru. Once Monbooru can't be reached, the rest goes unchecked
  /// (monloader skips duplicates itself): each try would take until its
  /// time limit. Returns once the last job is done, which may take minutes;
  /// until it is their turn the posts already count as being sent, so they
  /// can't be sent twice meanwhile.
  Future<MonbooruBatchReport> sendAll(
    List<Post> posts,
    Iterable<Server> servers,
  ) async {
    final wanted = <Post>[];
    for (final post in posts) {
      final state = stateOf(post);
      if (state.isInMonbooru || state.isBusy) continue;
      _set(post, const MonbooruPostState(MonbooruPostStatus.sending));
      wanted.add(post);
    }

    final toSend = <Post>[];
    var canCheck = true;
    for (final post in wanted) {
      final lookup = canCheck ? await _check(post, servers) : _unknown;
      canCheck = canCheck && !lookup.unreachable;
      if (lookup.found ?? false) {
        _set(post, const MonbooruPostState(MonbooruPostStatus.present));
      } else {
        toSend.add(post);
      }
    }
    final alreadyThere = posts.length - toSend.length;

    final reports = <Future<MonbooruSendReport>>[];
    MonbooruError? firstError;
    for (final post in toSend) {
      final completer = Completer<MonbooruSendReport>();
      reports.add(completer.future);
      final error = await send(post, onReport: completer.complete);
      firstError ??= error;
      // monloader not set up or unreachable: the rest would fail the same.
      if (error != null &&
          error.kind != MonbooruErrorKind.noUrl &&
          error.kind != MonbooruErrorKind.http) {
        for (final post in toSend.skip(reports.length)) {
          _set(
            post,
            MonbooruPostState(MonbooruPostStatus.failed, error: error),
          );
        }
        break;
      }
    }

    final done = await Future.wait(reports);
    int count(bool Function(MonbooruSendReport r) test) =>
        done.where(test).length;
    return MonbooruBatchReport(
      added: count((r) => r.outcome == MonbooruOutcome.added),
      duplicate: count((r) => r.outcome == MonbooruOutcome.duplicate),
      skipped: count((r) => r.outcome == MonbooruOutcome.skipped),
      failed: count((r) => r.isFailure) + (toSend.length - done.length),
      unconfirmed: count((r) => r.unconfirmed),
      alreadyThere: alreadyThere,
      error: firstError,
    );
  }
}
