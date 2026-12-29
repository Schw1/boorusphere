import 'dart:io';

import 'package:boorusphere/data/repository/for_you_sources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUp(() async {
    Hive.init(Directory.systemTemp.createTempSync('for_you_sources').path);
    await ForYouSources.openBox();
  });

  tearDown(Hive.close);

  test('hits are counted per tag and kept', () async {
    final sources = ForYouSources.fromOpenBox()
      ..record('1-Danbooru', ['cat_ears', 'hat'])
      ..record('2-Danbooru', ['cat_ears']);
    await sources.flush();
    expect(
      ForYouSources.fromOpenBox().hits({'1-Danbooru', '2-Danbooru', 'x'}),
      {'cat_ears': 2, 'hat': 1},
    );
  });
}
