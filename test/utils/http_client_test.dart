import 'dart:io';

import 'package:boorusphere/utils/http/overrides.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings of the client reach the wrapped one', () {
    final inner = HttpClient();
    final client = CustomHttpClient(inner, cookieJar: CookieJar())
      ..connectionTimeout = const Duration(seconds: 3)
      ..maxConnectionsPerHost = 4
      ..userAgent = 'Test';
    addTearDown(client.close);

    expect(inner.connectionTimeout, const Duration(seconds: 3));
    expect(inner.maxConnectionsPerHost, 4);
    expect(inner.userAgent, 'Test');
    expect(client.connectionTimeout, const Duration(seconds: 3));
  });
}
