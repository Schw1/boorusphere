import 'dart:io';

import 'package:boorusphere/data/repository/for_you_snapshots.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Box<String> box;
  late ForYouSnapshots store;

  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('snapshots').path);
    await ForYouSnapshots.openBox();
    box = Hive.box<String>(ForYouSnapshots.boxName);
  });

  setUp(() async {
    await box.clear();
    store = ForYouSnapshots.fromOpenBox();
  });

  tearDownAll(Hive.close);

  test('the feed and the one before it are kept apart', () async {
    await store.write('D', {'a': 1});
    await store.write('D', {'a': 2}, previous: true);
    expect(store.read('D')?['a'], 1);
    expect(store.read('D', previous: true)?['a'], 2);
    expect(store.read('E'), isNull);

    await store.write('D', null, previous: true);
    expect(store.read('D', previous: true), isNull);
  });

  test('only the feeds of the last servers are kept', () async {
    for (var i = 0; i <= ForYouSnapshots.limit; i++) {
      await store.write('S$i', {
        'a': i,
      }, now: DateTime.fromMillisecondsSinceEpoch(1000 + i));
    }
    expect(store.read('S0'), isNull);
    expect(store.read('S1')?['a'], 1);
    expect(box.length, ForYouSnapshots.limit);
  });

  test('a broken entry is no feed', () async {
    await box.put('current\nD', 'not json');
    expect(store.read('D'), isNull);
  });

  test('without a box it lasts as long as the object', () async {
    final memory = ForYouSnapshots();
    await memory.write('D', {'a': 1});
    expect(memory.read('D')?['a'], 1);
    await memory.write('D', null);
    expect(memory.read('D'), isNull);
  });
}
