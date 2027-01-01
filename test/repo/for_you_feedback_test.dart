import 'dart:io';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/for_you_feedback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

Post _post(int id, List<String> tags) =>
    Post(id: id, serverId: 'Danbooru', tags: tags);

void main() {
  late ForYouFeedback feedback;

  setUp(() async {
    Hive.init(Directory.systemTemp.createTempSync('for_you').path);
    await ForYouFeedback.openBoxes();
    feedback = ForYouFeedback.fromOpenBoxes();
  });

  tearDown(Hive.close);

  test('tags: more, less, forget, kept across opening', () async {
    await feedback.setTag('Cat_Ears', ForYouTagChoice.more);
    await feedback.setTag('glasses', ForYouTagChoice.less);
    await feedback.setTag('hat', ForYouTagChoice.less);
    await feedback.setTag('hat', null);
    await feedback.setTag('scarf', ForYouTagChoice.never);
    await feedback.setTag('', ForYouTagChoice.more);
    // a new store on the same boxes (the next app start)
    feedback = ForYouFeedback.fromOpenBoxes();
    expect(feedback.choiceOf('cat_ears'), ForYouTagChoice.more);
    expect(feedback.choiceOf('glasses'), ForYouTagChoice.less);
    expect(feedback.choiceOf('hat'), isNull);
    expect(feedback.tagsWith(ForYouTagChoice.more), ['cat_ears']);
    expect(feedback.choiceOf('scarf'), ForYouTagChoice.never);
    final taste = feedback.taste();
    expect(taste.more, {'cat_ears'});
    expect(taste.less, {'glasses'});
    expect(taste.never, {'scarf'});
  });

  test('hidden posts: keys, tags counted, oldest dropped', () async {
    final changes = feedback.changes.value;
    await feedback.hide([
      _post(1, ['cat_ears', 'rating:safe', 'highres']),
      _post(2, ['cat_ears', 'hat']),
    ]);
    expect(feedback.changes.value, greaterThan(changes));
    expect(feedback.hiddenKeys, {'1-Danbooru', '2-Danbooru'});
    expect(feedback.taste().disliked, {'cat_ears': 2, 'hat': 1});
    expect(feedback.taste().dislikedPosts, 2);

    final old = DateTime(2020);
    await feedback.hide([
      for (var i = 0; i < ForYouFeedback.hiddenLimit; i++) _post(100 + i, []),
    ], now: old);
    expect(feedback.hiddenCount, ForYouFeedback.hiddenLimit);
    expect(feedback.hiddenKeys, containsAll(['1-Danbooru', '2-Danbooru']));
    // posts without tags count for nothing
    expect(feedback.taste().dislikedPosts, 2);

    await feedback.clearHidden();
    expect(feedback.hiddenKeys, isEmpty);
  });

  test('thumbs up and down take each other back', () async {
    final post = _post(7, ['cat_ears']);
    await feedback.like(post, now: DateTime(2024));
    await feedback.like(_post(8, ['hat']), now: DateTime(2025));
    expect(feedback.isLiked(post), isTrue);
    expect(feedback.likedPosts().map((it) => it.post.id), [8, 7]);
    expect(feedback.likedPosts().last.post.tags, ['cat_ears']);

    await feedback.hide([post]);
    expect(feedback.isLiked(post), isFalse);
    expect(feedback.isHidden(post), isTrue);
    await feedback.like(post);
    expect(feedback.isHidden(post), isFalse);
    expect(feedback.isLiked(post), isTrue);

    await feedback.unlike(post);
    expect(feedback.likedCount, 1);
    await feedback.hide([post]);
    await feedback.unhide(post);
    expect(feedback.hiddenCount, 0);
    await feedback.clearLiked();
    expect(feedback.likedPosts(), isEmpty);
  });

  test('backup round trip adds to what is there', () async {
    await feedback.setTag('cat_ears', ForYouTagChoice.more);
    await feedback.setTag('scarf', ForYouTagChoice.never);
    await feedback.hide([
      _post(1, ['hat']),
    ]);
    await feedback.like(_post(2, ['umbrella']));
    final exported = feedback.export();
    await feedback.setTag('cat_ears', null);
    await feedback.setTag('scarf', null);
    await feedback.clearHidden();
    await feedback.clearLiked();
    await feedback.setTag('glasses', ForYouTagChoice.less);

    await feedback.import({
      ...exported,
      'tags': {...exported['tags']! as Map, 'bad': 7, 3: 1},
    });
    expect(feedback.choiceOf('cat_ears'), ForYouTagChoice.more);
    expect(feedback.choiceOf('glasses'), ForYouTagChoice.less);
    expect(feedback.choiceOf('scarf'), ForYouTagChoice.never);
    expect(feedback.choiceOf('bad'), isNull);
    expect(feedback.likedPosts().single.post.tags, ['umbrella']);
    expect(feedback.hiddenKeys, {'1-Danbooru'});
    expect(feedback.taste().disliked, {'hat': 1});
    await feedback.import('broken');
    expect(feedback.hiddenCount, 1);
  });
}
