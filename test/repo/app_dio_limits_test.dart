import 'dart:io';

import 'package:boorusphere/data/dio/app_dio.dart';
import 'package:boorusphere/data/repository/version/entity/app_version.dart';
import 'package:boorusphere/domain/repository/env_repo.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _EnvRepo extends Mock implements EnvRepo {}

DioException _error(DioExceptionType type, {int? status}) {
  final options = RequestOptions(path: 'https://booru.example.org/index.php');
  return DioException(
    requestOptions: options,
    response: status == null
        ? null
        : Response(requestOptions: options, statusCode: status),
    type: type,
  );
}

void main() {
  late AppDio dio;

  setUp(() {
    final env = _EnvRepo();
    when(() => env.appVersion).thenReturn(AppVersion.zero);
    dio = AppDio(cookieJar: CookieJar(), envRepo: env);
  });

  tearDown(() => dio.close(force: true));

  test('requests to a booru have a time limit', () {
    expect(dio.options.connectTimeout, AppDio.connectLimit);
    expect(dio.options.receiveTimeout, AppDio.receiveLimit);
  });

  test('a server that never answers ends in a timeout', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    var connections = 0;
    server.listen((socket) {
      connections++;
      socket.listen((_) {}, onError: (_) {});
    });

    await expectLater(
      dio.get<Object?>(
        'http://127.0.0.1:${server.port}/',
        options: Options(receiveTimeout: const Duration(milliseconds: 50)),
      ),
      throwsA(
        isA<DioException>().having(
          (it) => it.type,
          'type',
          DioExceptionType.receiveTimeout,
        ),
      ),
    );
    expect(connections, 2, reason: 'asked again once');
  });

  test('a timeout is retried once, other failures as before', () async {
    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      expect(await AppDio.shouldRetry(_error(type), 1), isTrue);
      expect(await AppDio.shouldRetry(_error(type), 2), isFalse);
    }
    final busy = _error(DioExceptionType.badResponse, status: 503);
    expect(await AppDio.shouldRetry(busy, 4), isTrue);
    final missing = _error(DioExceptionType.badResponse, status: 404);
    expect(await AppDio.shouldRetry(missing, 1), isFalse);
    final cancelled = _error(DioExceptionType.cancel);
    expect(await AppDio.shouldRetry(cancelled, 1), isFalse);
  });
}
