import 'package:boorusphere/data/repository/server/entity/server.dart';

/// One search of a feed: a tag on a server, and the next page to load.
/// A [discovered] tag is a new one the feed came across
/// (`ForYou.discover`). A [random] search asks for a random order, kept by
/// its [seed].
class FeedQuery {
  FeedQuery(
    this.tag,
    this.server, {
    this.startPage = 0,
    this.seed = 1,
    this.discovered = false,
    this.companion,
    bool random = false,
  }) : _random = random {
    page = this.random ? 0 : startPage;
  }

  final String tag;

  /// A second tag searched together with [tag], until [dropCompanion].
  String? companion;

  /// What is searched for.
  String get text => companion == null ? tag : '$tag $companion';

  List<String> get tags => [tag, ?companion];

  final Server server;
  final bool discovered;

  /// Two tags and a random order are too much for some boorus: with a
  /// [companion], the newest posts are asked for.
  bool get random => _random && companion == null;
  final bool _random;
  final int seed;

  /// The page a search for the newest posts starts at; at random, every
  /// page is another draw.
  final int startPage;
  late int page;
  bool done = false;

  /// Whether it brought any posts yet.
  bool found = false;

  /// Goes on with [tag] alone, from the start.
  void dropCompanion() {
    companion = null;
    page = random ? 0 : startPage;
  }

  Map<String, dynamic> toJson() => {
    'tag': tag,
    'companion': ?companion,
    'server': server.id,
    'discovered': discovered,
    'random': _random,
    'seed': seed,
    'startPage': startPage,
    'page': page,
    'done': done,
    'found': found,
  };

  /// The search [toJson] kept, null if its server is gone.
  static FeedQuery? fromJson(
    Map<String, dynamic> json,
    Server? Function(String id) serverOf,
  ) {
    final server = serverOf(json['server'] as String);
    if (server == null) return null;
    return FeedQuery(
        json['tag'] as String,
        server,
        companion: json['companion'] as String?,
        discovered: json['discovered'] as bool,
        random: json['random'] as bool,
        seed: json['seed'] as int,
        startPage: json['startPage'] as int,
      )
      ..page = json['page'] as int
      ..done = json['done'] as bool
      ..found = json['found'] as bool;
  }
}
