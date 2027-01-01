import 'dart:async';
import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

class ErrorInfo extends HookWidget {
  const ErrorInfo({
    super.key,
    this.error,
    this.stackTrace,
    this.textAlign = TextAlign.center,
    this.style,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.padding = const EdgeInsets.symmetric(vertical: 16),
  });

  final Object? error;
  final StackTrace? stackTrace;
  final TextAlign textAlign;
  final CrossAxisAlignment crossAxisAlignment;
  final TextStyle? style;
  final EdgeInsets padding;

  static bool _isTimeout(Object? e) =>
      e is TimeoutException ||
      e is DioException &&
          switch (e.type) {
            DioExceptionType.connectionTimeout ||
            DioExceptionType.sendTimeout ||
            DioExceptionType.receiveTimeout => true,
            _ => false,
          };

  /// [error] in words, with the host it is about if that is known.
  static String describe(Object? error, Translations t) {
    final texts = t.error;
    dynamic e = error;
    String? host;
    while (true) {
      if (_isTimeout(e)) {
        host = e is DioException ? e.requestOptions.uri.host : host;
        return host == null || host.isEmpty
            ? texts.timeout
            : texts.timeoutHost(host: host);
      } else if (e is HandshakeException) {
        return host == null ? texts.insecure : texts.insecureHost(host: host);
      } else if (e is HttpException || e is SocketException) {
        if (host == null && e is SocketException) {
          host = e.address?.host;
        }
        return host == null
            ? texts.connection
            : texts.connectionHost(host: host);
      } else if (e is DioException) {
        host = e.requestOptions.uri.host;
        e = e.error;
      } else if (e == null) {
        return texts.unknown;
      } else {
        try {
          // let's try to obtain exception message
          return e.message;
        } catch (_) {
          return '$e';
        }
      }
    }
  }

  bool get traceable =>
      stackTrace != null && !_isTimeout(error) && error is! BooruError;

  @override
  Widget build(BuildContext context) {
    final showTrace = useState(false);
    void toggleStacktrace() => showTrace.value = !showTrace.value;

    return Padding(
      padding: padding,
      child: InkWell(
        onTap: traceable ? toggleStacktrace : null,
        child: Column(
          crossAxisAlignment: crossAxisAlignment,
          children: [
            DefaultTextStyle(
              style: style ?? DefaultTextStyle.of(context).style,
              child: Text(describe(error, context.t), textAlign: textAlign),
            ),
            if (showTrace.value && stackTrace != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 8),
                    child: Text(context.t.error.stacktrace),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 128),
                    child: SingleChildScrollView(
                      child: Text(stackTrace.toString()),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
