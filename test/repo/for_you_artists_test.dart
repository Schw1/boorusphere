import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_artists.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

Post _by(int id, List<String> artists) =>
    Post(id: id, serverId: 'D', tagsArtist: artists);

void main() {
  late ForYouArtists store;

  setUpAll(() async {
    Hive.init(Directory.systemTemp.createTempSync('artists').path);
    await ForYouArtists.openBoxes();
  });

  setUp(() async {
    await Hive.box<int>(ForYouArtists.choicesBoxName).clear();
    await Hive.box<int>(ForYouArtists.seenBoxName).clear();
    store = ForYouArtists.fromOpenBoxes();
  });

  tearDownAll(Hive.close);

  final posts = [
    _by(1, ['a']),
    _by(2, ['a', 'banned_artist']),
    _by(3, ['b', 'banned_artist']),
    _by(4, ['c']),
    _by(5, ['c']),
    _by(6, ['c']),
  ];

  List<String> names() => [for (final it in store.pick(posts)) it.name];

  test('artists of several liked posts, best liked first', () {
    expect(names(), ['c', 'a']);
  });

  test('a post that is a favorite and a download counts once', () {
    expect(store.pick([posts[2], posts[2]]), isEmpty);
  });

  test('newer likes put an artist further up', () {
    final picked = store.pick(posts, weightOf: (post) => post.id < 3 ? 2 : 1);
    expect(picked.map((it) => it.name), ['a', 'c']);
  });

  test('followed ones come first, hidden ones not at all', () async {
    await store.choose(' Some One ', ArtistChoice.follow);
    await store.choose('b', ArtistChoice.follow);
    await store.choose('c', ArtistChoice.hide);
    expect(names(), ['b', 'some_one', 'a']);

    await store.choose('c', null);
    expect(names(), ['b', 'some_one', 'c', 'a']);
  });

  test('what was seen only goes up', () async {
    expect(store.seenUpTo('D', 'a'), isNull);
    await store.markSeen('D', {'a': 10, 'b': -1});
    await store.markSeen('D', {'a': 7});
    expect(store.seenUpTo('D', 'a'), 10);
    expect(store.seenUpTo('D', 'b'), isNull);
    expect(store.seenUpTo('E', 'a'), isNull);
  });

  test('choices survive a backup, broken ones are skipped', () async {
    await store.choose('a', ArtistChoice.follow);
    await store.choose('b', ArtistChoice.hide);
    final backup = store.export();
    await store.choose('a', null);
    await store.choose('b', null);

    await store.import({...backup, 'x': 5, '': 1, 'y': 'no'});
    expect(store.chosen(ArtistChoice.follow), ['a']);
    expect(store.chosen(ArtistChoice.hide), ['b']);
    await store.import('nonsense');
    expect(store.chosen(ArtistChoice.follow), ['a']);
  });
}
