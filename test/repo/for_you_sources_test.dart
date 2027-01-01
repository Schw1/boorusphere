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

  test('the oldest are forgotten, but not what the user liked', () async {
    final sources = ForYouSources.fromOpenBox();
    DateTime at(int i) => DateTime.fromMillisecondsSinceEpoch(i);
    sources
      ..record('liked', ['cat_ears'], now: at(0))
      ..record('old', ['hat'], now: at(1))
      ..hits({'liked'});
    for (var i = 2; i < ForYouSources.limit + 20; i++) {
      sources.record('$i', ['x'], now: at(i));
      // one write at a time, like in use
      if (i % 10 == 0) await sources.flush();
    }
    await sources.flush();
    expect(sources.hits({'liked'}), {'cat_ears': 1});
    expect(sources.tagsOf('old'), isEmpty);
    expect(sources.tagsOf('${ForYouSources.limit + 19}'), ['x']);
  });
}
