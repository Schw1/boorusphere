import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/monbooru_json_parser.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/monbooru_history.dart';
import 'package:boorusphere/presentation/provider/monbooru_queue.dart';
import 'package:boorusphere/presentation/provider/monbooru_sender.dart';
import 'package:boorusphere/presentation/provider/monbooru_verifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const _monbooru = Server(
  id: 'Monbooru',
  homepage: 'http://192.168.0.10:8455',
  searchParserId: MonbooruJsonParser.parserId,
);

String _md5(int id) => '$id'.padLeft(32, 'a');

Post _post(int id) => Post(id: id, serverId: 'D', md5: _md5(id));

/// A Monbooru with the posts of [ids], or one that can't be reached.
class _Monbooru implements HttpClientAdapter {
  Set<int> ids = {};
  bool isDown = false;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    if (isDown) throw const SocketException('no route');
    final md5 = options.uri.queryParameters['q']!.replaceFirst('md5:', '');
    return ResponseBody.fromString(
      jsonEncode({'total': ids.map(_md5).contains(md5) ? 1 : 0}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MonbooruHistory history;
  late MonbooruVerifier verifier;
  late _Monbooru monbooru;
  late Map<int, MonbooruJobLookup> jobs;
  late List<int> askedJobs;

  final now = DateTime(2027, 1, 1, 12);
  const unconfirmed = MonbooruSendReport(unconfirmed: true);

  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('verifier').path);
    await MonbooruHistory.openBox();
  });

  tearDownAll(Hive.close);

  setUp(() async {
    history = MonbooruHistory.fromOpenBox();
    await history.clear();
    monbooru = _Monbooru();
    jobs = {};
    askedJobs = [];
    verifier = MonbooruVerifier(
      history: history,
      servers: () => const [_monbooru],
      queue: MonbooruQueue(
        tokenOf: (_) => 'secret',
        client: Dio()..httpClientAdapter = monbooru,
      ),
      fetchJob: (id) async {
        askedJobs.add(id);
        return jobs[id] ?? const MonbooruJobLookup.error();
      },
    );
  });

  Future<void> sent(
    int id, {
    MonbooruSendReport? report = unconfirmed,
    int jobId = 0,
    Duration ago = const Duration(hours: 1),
  }) => history.record(
    _post(id),
    report: report,
    jobId: jobId,
    now: now.subtract(ago),
  );

  Future<MonbooruVerification> verify({bool asked = true}) async =>
      verifier.verify(await history.all(), asked: asked, now: now);

  Future<MonbooruOutcome?> outcomeOf(int id) async => (await history.all())
      .firstWhere((it) => it.post.id == id)
      .report
      ?.outcome;

  test('found in Monbooru: settled, without asking monloader', () async {
    monbooru.ids = {1};
    await sent(1, jobId: 9);
    final result = await verify();
    expect(result.present, 1);
    expect(result.toResend, isEmpty);
    expect(askedJobs, isEmpty);
    expect(await outcomeOf(1), MonbooruOutcome.present);
    // nothing left to check
    expect(verifier.isOpen((await history.all()).single), isFalse);
  });

  test('not there: missing, and the time of the send stays', () async {
    await sent(1);
    final result = await verify();
    expect(result.missing.single.post.id, 1);
    final entry = (await history.all()).single;
    expect(entry.report?.outcome, MonbooruOutcome.missing);
    expect(entry.isFailed, isTrue);
    expect(entry.time, now.subtract(const Duration(hours: 1)));
  });

  test('a missing one that turns up later is found', () async {
    await sent(1);
    await verify();
    monbooru.ids = {1};
    expect((await verify()).present, 1);
    expect(await outcomeOf(1), MonbooruOutcome.present);
  });

  test('checked by itself, nothing is called missing', () async {
    await sent(1);
    final result = await verify(asked: false);
    expect(result.missing, hasLength(1));
    expect((await history.all()).single.report?.unconfirmed, isTrue);
  });

  test('monloader knows what Monbooru does not', () async {
    await sent(1, report: null, jobId: 1);
    await sent(2, jobId: 2);
    await sent(3, jobId: 3);
    jobs = {
      1: const MonbooruJobLookup.found(MonbooruJob(id: 1, status: 'running')),
      2: const MonbooruJobLookup.found(
        MonbooruJob(id: 2, status: 'succeeded', created: 1),
      ),
      3: const MonbooruJobLookup.found(
        MonbooruJob(id: 3, status: 'failed', error: 'HTTP 404'),
      ),
    };
    final result = await verify();
    expect(
      (result.running, result.present, result.missing.single.post.id),
      (1, 1, 3),
    );
    expect(await outcomeOf(1), isNull);
    expect(await outcomeOf(2), MonbooruOutcome.added);
    expect(await outcomeOf(3), MonbooruOutcome.failed);
  });

  test('sent just now: not there yet is not missing', () async {
    await sent(1, ago: const Duration(minutes: 1));
    final result = await verify();
    expect(result.unclear, hasLength(1));
    expect(await outcomeOf(1), isNull);
  });

  test('servers that cannot be reached are asked once', () async {
    monbooru.isDown = true;
    for (var id = 1; id <= 3; id++) {
      await sent(id, jobId: id);
      jobs[id] = const MonbooruJobLookup.error(unreachable: true);
    }
    final result = await verify();
    expect(monbooru.requests, 1);
    expect(askedJobs, hasLength(1));
    expect(result.unclear, hasLength(3));
  });

  test('why a send failed is kept, unless it is there after all', () async {
    const report = MonbooruSendReport(
      error: MonbooruError(MonbooruErrorKind.http, '500'),
    );
    await sent(1, report: report);
    await sent(2, report: report);
    monbooru.ids = {2};
    final result = await verify();
    expect((result.present, result.missing.single.post.id), (1, 1));
    final entries = await history.all();
    expect(
      entries.firstWhere((it) => it.post.id == 1).report?.error?.detail,
      '500',
    );
    expect(await outcomeOf(2), MonbooruOutcome.present);
  });
}
