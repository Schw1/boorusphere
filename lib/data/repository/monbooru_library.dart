import 'dart:async';
import 'dart:math';

import 'package:boorusphere/data/repository/booru/entity/page_option.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/settings/entity/booru_rating.dart';
import 'package:flutter/foundation.dart';

/// Fetches page [page] of [server] with [option].
typedef MonbooruPageFetch =
    Future<Iterable<Post>> Function(Server server, PageOption option, int page);

/// A random sample of the user's Monbooru library: what they keep there is
/// what they like, so the "For you" feed counts it like favorites. It is
/// kept for [keep], so a refresh doesn't fetch it again.
class MonbooruLibrary {
  MonbooruLibrary._();

  /// Posts in a sample, fetched in pages of [pageSize].
  static const size = 600;
  static const pageSize = 100;

  /// How long a sample is kept; if pages of it failed, it is fetched again
  /// after [retry]. Each page is waited for at most [timeout].
  static const keep = Duration(minutes: 30);
  static const retry = Duration(minutes: 5);
  static const timeout = Duration(seconds: 15);

  /// The last sample, for the servers it was taken from.
  static ({String servers, DateTime at, bool ok, List<Post> posts})? _last;

  /// Forgets the last sample.
  @visibleForTesting
  static void reset() => _last = null;

  /// A sample of the Monbooru [servers] (with [rating]), or the one kept.
  /// If none of them can be reached, the last sample, if there is one.
  static Future<List<Post>> sample(
    List<Server> servers, {
    required BooruRating rating,
    required MonbooruPageFetch fetch,
    Random? random,
  }) async {
    if (servers.isEmpty) return const [];
    final key = [for (final it in servers) it.id].join('\n');
    final last = _last;
    if (last != null && last.servers == key) {
      final age = DateTime.now().difference(last.at);
      if (age < (last.ok ? keep : retry)) return last.posts;
    }
    final pages = max(1, (size / pageSize / servers.length).ceil());
    // one seed for all pages, so they don't repeat each other
    final option = PageOption(
      limit: pageSize,
      searchRating: rating,
      random: true,
      seed: 1 + (random ?? Random()).nextInt(0x7ffffffe),
    );
    Future<List<Post>?> page(Server server, int n) async {
      try {
        return (await fetch(server, option, n).timeout(timeout)).toList();
      } catch (_) {
        return null;
      }
    }

    // a page that fails or takes too long doesn't cost the others
    final fetched = await Future.wait([
      for (final server in servers)
        for (var n = 0; n < pages; n++) page(server, n),
    ]);
    final complete = fetched.every((it) => it != null);
    final posts = [...fetched.nonNulls.expand((it) => it)];
    final kept = fetched.any((it) => it != null)
        ? posts
        : last?.posts ?? const <Post>[];
    _last = (servers: key, at: DateTime.now(), ok: complete, posts: kept);
    return kept;
  }
}
