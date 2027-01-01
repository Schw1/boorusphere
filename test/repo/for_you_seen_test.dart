import 'dart:io';

import 'package:boorusphere/data/repository/for_you_seen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUp(() async {
    Hive.init(Directory.systemTemp.createTempSync('for_you_seen').path);
    await ForYouSeen.openBox();
  });

  tearDown(Hive.close);

  test('marks are kept across opening', () async {
    final seen = ForYouSeen.fromOpenBox()..mark('1-Danbooru');
    expect(seen.contains('1-Danbooru'), isTrue);
    await seen.flush();
    expect(ForYouSeen.fromOpenBox().contains('1-Danbooru'), isTrue);
    expect(ForYouSeen.fromOpenBox().contains('2-Danbooru'), isFalse);
  });

  test('a picture is known by its md5 on another booru', () async {
    final seen = ForYouSeen.fromOpenBox()..mark('1-Danbooru', md5: 'abc');
    await seen.flush();
    final again = ForYouSeen.fromOpenBox();
    expect(again.contains('9-Gelbooru', md5: 'abc'), isTrue);
    expect(again.contains('9-Gelbooru', md5: 'def'), isFalse);
    expect(again.contains('9-Gelbooru'), isFalse);
  });

  test('the oldest are forgotten', () async {
    final seen = ForYouSeen.fromOpenBox();
    for (var i = 0; i <= ForYouSeen.limit + 40; i++) {
      seen.mark('$i', now: DateTime.fromMillisecondsSinceEpoch(i));
    }
    await seen.flush();
    expect(seen.contains('0'), isFalse);
    expect(seen.contains('${ForYouSeen.limit + 40}'), isTrue);
  });
}
