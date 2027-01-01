import 'dart:math';
import 'dart:ui';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/post_notes.dart';
import 'package:boorusphere/data/repository/for_you.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/screens/post/post_notes_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

Post _post(int id, List<String> tags, {String server = 'Danbooru'}) =>
    Post(id: id, serverId: server, tags: tags);

void main() {
  group('ForYou', () {
    Map<String, double> all(List<Post> posts) => {
      for (final post in posts)
        for (final tag in post.tags) tag: 1,
    };

    test('pairs: a character with a motif, not with its series', () {
      final posts = [
        for (var i = 0; i < 10; i++)
          Post(
            id: i,
            serverId: 'Danbooru',
            tags: ['miku', 'vocaloid', 'aqua_hair', if (i < 7) 'twintails'],
            tagsCharacter: const ['miku'],
            tagsCopyright: const ['vocaloid'],
          ),
        for (var i = 10; i < 20; i++) _post(i, ['smile', 'twintails']),
      ];
      final weights = all(posts);
      // aqua_hair goes without saying with her
      expect(ForYou.pairs(['miku'], posts, weights: weights), {
        'miku': 'twintails',
      });
      // also the other way round, and never the same pair twice
      expect(ForYou.pairs(['twintails', 'miku'], posts, weights: weights), {
        'twintails': 'miku',
      });
      expect(
        ForYou.pairs(['miku'], posts, weights: weights, less: {'twintails'}),
        isEmpty,
      );
      expect(ForYou.pairs(['miku'], posts.take(2), weights: weights), isEmpty);
    });

    test('pairs: two motifs only if they are not the same thing', () {
      final posts = [
        for (var i = 0; i < 5; i++)
          _post(i, ['cat_ears', 'animal_ears', if (i < 4) 'maid']),
        for (var i = 5; i < 9; i++) _post(i, ['animal_ears', 'maid']),
        for (var i = 9; i < 12; i++) _post(i, ['cat_ears', 'animal_ears']),
      ];
      expect(ForYou.pairs(['cat_ears'], posts, weights: all(posts)), {
        'cat_ears': 'maid',
      });
    });

    test('interests: tags that found liked posts weigh more', () {
      final posts = [
        _post(1, ['a', 'b']),
        _post(2, ['a', 'b']),
      ];
      expect(ForYou.interests(posts, hits: {'b': 1}).first.$1, 'b');
      expect(ForYou.interests(posts, hits: {'b': 50}).first.$2, 4);
    });

    test('interests: a character counts double', () {
      final posts = [
        const Post(
          id: 1,
          serverId: 'Danbooru',
          tags: ['miku', 'smile'],
          tagsCharacter: ['miku'],
        ),
      ];
      expect(ForYou.interests(posts), [('miku', 2.0), ('smile', 1.0)]);
    });

    test('known: in a big library, one or two posts are not enough', () {
      final posts = [
        for (var i = 0; i < 100; i++)
          _post(i, ['often', if (i < 3) 'three', if (i < 2) 'two']),
      ];
      expect(ForYou.knownTags(posts), {'often', 'three'});
      // of a few posts, each counts
      expect(ForYou.knownTags(posts.take(10)), {'often', 'three', 'two'});
    });

    test('affinity: a favorite artist says more than a common tag', () {
      const common = ['long_hair', 'smile', 'blush', 'shirt', 'sky', 'hat'];
      final interests = [
        for (final tag in common) (tag, 250.0),
        ('artist', 24.0),
        ('maid', 15.0),
      ];
      final weights = ForYou.affinity(
        interests,
        total: 600,
        pages: [
          // the artist's own search doesn't make them a common tag
          (
            ['artist'],
            [
              for (var i = 0; i < 100; i++)
                _post(i, ['artist', if (i.isEven) ...common]),
            ],
          ),
          (
            ['other'],
            [
              for (var i = 100; i < 700; i++)
                _post(i, ['other', if (i.isEven) ...common]),
            ],
          ),
        ],
      );
      double of(List<String> tags) =>
          ForYou.score(_post(1, tags), weights: weights);
      expect(of(common), 0);
      expect(of(['artist']), greaterThan(of(['maid'])));
      expect(of(['artist', 'maid', ...common]), greaterThan(of(['artist'])));
    });

    test('score: matches add up, "less" lowers it', () {
      const weights = {'a': 3.0, 'b': 2.0, 'c': 2.0};
      double of(List<String> tags, {Set<String> less = const {}}) =>
          ForYou.score(_post(1, tags), weights: weights, less: less);
      expect(of(['a']), 3);
      expect(of(['b', 'c']), 4);
      expect(of(['other']), 0);
      expect(of(['a', 'b'], less: {'b'}), 1.5);
    });

    test('rank: best fit first, without one search taking over', () {
      final a = [
        for (var i = 0; i < 4; i++) _post(i, ['good']),
      ];
      final b = [
        _post(10, []),
        _post(11, ['good', 'fine']),
      ];
      final ranked = ForYou.rank(
        [a, b],
        weights: const {'good': 4.0, 'fine': 4.0},
      );
      expect(ranked.map((it) => it.id), [11, 0, 1, 2, 3, 10]);
    });

    test('interleave: never more than the share of discovered posts', () {
      List<Post> from(int start, int count) => [
        for (var i = 0; i < count; i++) _post(start + i, []),
      ];
      List<int> ids(List<Post> posts) => [for (final it in posts) it.id];

      final even = ForYou.interleave(from(0, 8), from(100, 2));
      expect(ids(even.posts), [0, 1, 2, 3, 100, 4, 5, 6, 7, 101]);
      expect(even.rest, isEmpty);

      for (final percent in [0, 5, 10, 15, 20, 35, 50]) {
        final (:posts, :rest) = ForYou.interleave(
          from(0, 100),
          from(1000, 400),
          share: percent / 100,
        );
        final fresh = posts.where((it) => it.id >= 1000).length;
        expect(fresh / posts.length, closeTo(percent / 100, 0.01));
        expect(fresh + rest.length, 400);
      }

      expect(ForYou.interleave(from(0, 2), const []).posts, hasLength(2));
      final onlyNew = ForYou.interleave(const [], from(100, 2));
      expect(onlyNew.posts, isEmpty);
      expect(onlyNew.rest, hasLength(2));
    });

    test('tags of a post', () {
      expect(
        ForYou.tagsOf(
          _post(1, [
            'Cat_Ears',
            'rating:safe',
            'highres',
            'tag:"big hat"',
            'glasses',
            'tag:glasses',
            '',
          ]),
        ),
        {'cat_ears', 'glasses'},
      );
    });

    test('interests: counted per post, common ones dropped', () {
      final posts = [
        for (var i = 0; i < 10; i++)
          _post(i, [
            '1girl',
            if (i < 4) 'cat_ears',
            if (i < 2) 'glasses',
            if (i == 1) 'once',
            if (i < 3) 'blocked_tag',
          ]),
        // same post again (favorite and sent): counted once
        _post(0, ['cat_ears', 'glasses']),
      ];
      final interests = ForYou.interests(posts, blocked: {'blocked_tag'});
      // 1girl is in every post; a tag of one post counts too
      expect(interests, [('cat_ears', 4.0), ('glasses', 2.0), ('once', 1.0)]);
    });

    test('pick: different tags, at most the pool', () {
      final interests = [('a', 10), ('b', 5), ('c', 1)];
      final picked = ForYou.pick(interests, count: 2, random: Random(1));
      expect(picked, hasLength(2));
      expect(picked.toSet(), hasLength(2));
      expect(ForYou.pick(interests, count: 9, random: Random(2)).toSet(), {
        'a',
        'b',
        'c',
      });
      expect(ForYou.pick(const []), isEmpty);
      // every tag can come up, unless only the top ones are asked for
      final forty = [for (var i = 0; i < 40; i++) ('t$i', 40 - i)];
      expect(ForYou.pick(forty, count: 40, random: Random(4)), hasLength(40));
      expect(
        ForYou.pick(forty, count: 40, top: 10, random: Random(4)).toSet(),
        {for (var i = 0; i < 10; i++) 't$i'},
      );
      // the last pick is avoided while there are enough others
      final many = [for (var i = 0; i < 10; i++) ('t$i', 10 - i)];
      for (var seed = 0; seed < 20; seed++) {
        final next = ForYou.pick(
          many,
          count: 4,
          avoid: {'t0', 't1', 't2', 't3'},
          random: Random(seed),
        );
        expect(next.toSet().intersection({'t0', 't1', 't2', 't3'}), isEmpty);
      }
      // too few others: may come again
      expect(
        ForYou.pick(
          interests,
          count: 3,
          avoid: {'a'},
          random: Random(3),
        ).toSet(),
        {'a', 'b', 'c'},
      );
    });

    test('mix takes turns and skips seen and doubles', () {
      final a = [_post(1, []), _post(2, []), _post(3, [])];
      final b = [_post(2, []), _post(4, [])];
      final mixed = ForYou.rank([a, b], seen: {'3-Danbooru'});
      expect(mixed.map((it) => it.id), [1, 2, 4]);
    });

    group('taste', () {
      final posts = [
        for (var i = 0; i < 5; i++)
          _post(i, [
            'cat_ears',
            if (i < 3) 'glasses',
            if (i < 2) 'hat',
            if (i < 2) 'scarf',
          ]),
      ];

      test('not interested posts count against their tags in proportion', () {
        final interests = ForYou.interests(
          posts,
          taste: const ForYouTaste(
            disliked: {'cat_ears': 2, 'hat': 1, 'scarf': 2},
            dislikedPosts: 2,
          ),
        );
        // n liked, d not: n × n / (n + d)
        expect(interests.map((it) => it.$1), [
          'cat_ears',
          'glasses',
          'hat',
          'scarf',
        ]);
        expect(interests[0].$2, closeTo(25 / 7, 1e-9));
        expect(interests[1].$2, 3.0);
        expect(interests[2].$2, closeTo(4 / 3, 1e-9));
        // two liked, two thumbs down: still there, at half
        expect(interests[3].$2, 1.0);
      });

      test('suspects: often in thumbs down, hardly in what is liked', () {
        final liked = [
          for (var i = 0; i < 10; i++)
            _post(i, [
              'cat_ears',
              if (i == 0) 'muscular',
              if (i < 5) 'glasses',
            ]),
        ];
        final suspects = ForYou.suspects(
          liked,
          blocked: {'blocked'},
          taste: const ForYouTaste(
            less: {'hat'},
            disliked: {
              'muscular': 4,
              'gore': 3,
              'glasses': 6,
              'rare': 2,
              'everywhere': 9,
              'hat': 5,
              'blocked': 5,
            },
            dislikedPosts: 10,
          ),
        );
        // glasses is liked too often, rare is too rare, everywhere too
        // general, hat already less, blocked blocked
        expect(suspects, [('muscular', 4), ('gore', 3)]);
        expect(ForYou.suspects(liked), isEmpty);
      });

      test('more counts more, less counts less, never not at all', () {
        final interests = ForYou.interests(
          posts,
          blocked: {'blocked'},
          taste: const ForYouTaste(
            less: {'glasses'},
            never: {'scarf'},
            more: {'hat', 'discovered', 'blocked'},
          ),
        );
        expect(interests, [
          ('hat', 2.0 * ForYou.moreFactor),
          ('cat_ears', 5.0),
          ('discovered', 1.0 * ForYou.moreFactor),
          ('glasses', 3 * ForYou.lessFactor),
        ]);
      });

      test('more: at least as much as the 5th most common tag', () {
        final many = [
          for (var i = 0; i < 20; i++)
            _post(i, [
              for (var tag = 0; tag < 10; tag++)
                if (i < 10 - tag) 't$tag',
            ]),
        ];
        final interests = ForYou.interests(
          many,
          taste: const ForYouTaste(more: {'new', 't8'}),
        );
        // t4 is in 6 posts
        expect(interests, contains(('new', 6.0)));
        expect(interests, contains(('t8', 6.0)));
      });
    });

    test('discover: new tags of the feed, named ones first', () {
      Post named(int id, List<String> tags, {List<String> artist = const []}) =>
          Post(id: id, serverId: 'Danbooru', tags: tags, tagsArtist: artist);
      final results = [
        // an older copy of post 0: the later one counts
        named(0, ['umbrella']),
        for (var i = 0; i < 10; i++)
          named(
            i,
            [
              'cat_ears',
              'everywhere',
              if (i < 3) 'some_artist',
              if (i < 4) 'umbrella',
              if (i < 2) 'too_rare',
              if (i < 3) 'blocked',
            ],
            artist: [if (i < 3) 'Some_Artist'],
          ),
      ];
      expect(
        ForYou.discover(results, known: {'cat_ears'}, exclude: {'blocked'}),
        // everywhere: in more than 40 % of the posts, too general
        [('some_artist', 6), ('umbrella', 4)],
      );
      expect(ForYou.discover(const []), isEmpty);
    });
  });

  group('PostNotes', () {
    const danbooru = Server(
      id: 'Danbooru',
      homepage: 'https://danbooru.donmai.us',
      searchUrl: 'posts.json?tags={tags}&page={page-id}&limit={post-limit}',
    );
    const yandere = Server(
      id: 'yande.re',
      homepage: 'https://yande.re',
      searchUrl: 'post.json?tags={tags}&page={page-id}&limit={post-limit}',
    );
    const translated = Post(
      id: 5,
      originalFile: 'https://x/5.jpg',
      tags: ['translated', 'cat'],
    );

    test('only posts tagged as translated are asked', () {
      expect(
        PostNotes.urlOf(danbooru, translated),
        'https://danbooru.donmai.us/notes.json?search[post_id]=5'
        '&search[is_active]=true&limit=200',
      );
      expect(
        PostNotes.urlOf(yandere, translated),
        'https://yande.re/note.json?post_id=5',
      );
      expect(
        PostNotes.urlOf(
          danbooru,
          const Post(id: 5, originalFile: 'x', tags: ['cat']),
        ),
        isNull,
      );
      expect(
        PostNotes.urlOf(
          const Server(id: 'g', homepage: 'https://g', searchUrl: 'x'),
          translated,
        ),
        isNull,
      );
    });

    test('parse: active notes with text', () {
      final notes = PostNotes.parse([
        {'x': 10, 'y': 20, 'width': 30, 'height': 40, 'body': 'Hello<br>world'},
        {
          'x': 1,
          'y': 1,
          'width': 1,
          'height': 1,
          'body': 'x',
          'is_active': false,
        },
        {'x': 1, 'y': 1, 'width': 0, 'height': 1, 'body': 'x'},
        {'x': '5', 'y': '6', 'width': '7', 'height': '8', 'body': '<b>  </b>'},
        'junk',
      ]);
      expect(notes, hasLength(1));
      expect(notes.single.x, 10);
      expect(notes.single.text, 'Hello\nworld');
      expect(PostNotes.parse({'error': 1}), isEmpty);
    });

    test('Monbooru annotations', () {
      const monbooru = Server(
        id: 'Monbooru',
        homepage: 'https://booru.example',
        searchUrl: 'api/v1/images/search?q={tags}',
        urlSuffix: '&gallery=main',
      );
      expect(
        PostNotes.urlOf(monbooru, const Post(id: 9, originalFile: 'x')),
        'https://booru.example/api/v1/images/9?gallery=main',
      );
      expect(
        PostNotes.urlOf(monbooru, const Post(id: 9, pageCount: 20)),
        isNull,
        reason: 'archive',
      );
      final notes = PostNotes.parse({
        'id': 9,
        'annotations': [
          {
            'site': 'danbooru',
            'x': 1,
            'y': 2,
            'w': 3,
            'h': 4,
            'body': '[b]Hi[/b]',
            'body_text': 'Hi',
          },
          {'x': 1, 'y': 2, 'w': 3, 'h': 4, 'body': 'plain'},
        ],
      });
      expect(notes.map((it) => it.text), ['Hi', 'plain']);
      expect(notes.first.width, 3);
      expect(PostNotes.parse({'id': 9}), isEmpty);
    });

    test('HTML to text', () {
      expect(
        PostNotes.toText(
          '<p>Tom &amp; Jerry</p><div class="x">say &quot;hi&quot;&#33;</div>',
        ),
        'Tom & Jerry\nsay "hi"!',
      );
    });

    test('where the image is drawn', () {
      // wide image in a tall box: full width, centered vertically
      expect(
        PostNotesOverlay.imageRect(const Size(400, 800), 2000, 1000),
        const Rect.fromLTWH(0, 300, 400, 200),
      );
      expect(
        PostNotesOverlay.imageRect(const Size(400, 800), 0, 0),
        const Rect.fromLTWH(0, 0, 400, 800),
      );
    });
  });
}
