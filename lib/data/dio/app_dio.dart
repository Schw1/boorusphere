import 'dart:async';

import 'package:boorusphere/data/dio/headers_interceptor.dart';
import 'package:boorusphere/domain/repository/env_repo.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:dio_smart_retry/dio_smart_retry.dart';
import 'package:flutter/foundation.dart';

class AppDio with DioMixin implements Dio {
  AppDio({required CookieJar cookieJar, required EnvRepo envRepo}) {
    options = BaseOptions(
      connectTimeout: connectLimit,
      receiveTimeout: receiveLimit,
    );
    httpClientAdapter = IOHttpClientAdapter();
    final retryDelays = List.generate(5, (index) {
      return Duration(milliseconds: 400 + (100 * (index + 1)));
    });

    interceptors
      ..add(CookieManager(cookieJar))
      ..add(HeadersInterceptor(envRepo))
      ..add(
        RetryInterceptor(
          dio: this,
          retries: retryDelays.length,
          retryDelays: retryDelays,
          retryEvaluator: shouldRetry,
        ),
      );
  }

  /// How long connecting may take, and how long a server may send nothing.
  /// Without limits an unreachable server (e.g. one at home while away)
  /// kept the app loading for minutes, a silent one forever.
  static const connectLimit = Duration(seconds: 10);
  static const receiveLimit = Duration(seconds: 20);

  static final _default = DefaultRetryEvaluator(defaultRetryableStatuses);

  /// Whether a failed request is sent again ([attempt] counts from 1): as
  /// dio_smart_retry decides, but only once after a timeout, or its five
  /// retries would add up to the wait the limits are there to avoid.
  @visibleForTesting
  static FutureOr<bool> shouldRetry(DioException error, int attempt) =>
      switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout => attempt <= 1,
        _ => _default.evaluate(error, attempt),
      };
}
