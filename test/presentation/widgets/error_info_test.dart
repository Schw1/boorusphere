import 'dart:async';
import 'dart:io';

import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/widgets/error_info.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = AppLocale.en.buildSync();
  String describe(Object? error) => ErrorInfo.describe(error, t);

  DioException dio(DioExceptionType type, [Object? error]) => DioException(
    requestOptions: RequestOptions(path: 'https://booru.example.org/posts'),
    type: type,
    error: error,
  );

  test('timeouts name the server', () {
    expect(
      describe(dio(DioExceptionType.connectionTimeout)),
      "booru.example.org didn't answer in time",
    );
    expect(
      describe(dio(DioExceptionType.receiveTimeout)),
      "booru.example.org didn't answer in time",
    );
    expect(describe(TimeoutException('')), t.error.timeout);
  });

  test('connection problems name the server', () {
    expect(
      describe(
        dio(DioExceptionType.connectionError, const SocketException('x')),
      ),
      'Failed to connect to booru.example.org',
    );
    expect(
      describe(dio(DioExceptionType.unknown, const HandshakeException())),
      'Cannot establish a secure connection to booru.example.org',
    );
    expect(describe(const SocketException('x')), 'Connection failed');
  });

  test('errors without a known reason still say something', () {
    expect(describe(null), t.error.unknown);
    expect(describe(dio(DioExceptionType.unknown)), t.error.unknown);
    expect(describe('plain text'), 'plain text');
  });
}
