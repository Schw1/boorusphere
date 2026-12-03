import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_util.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:dio/dio.dart';

class ShimmieXmlParser extends BooruParser {
  @override
  final id = 'Shimmie.xml';

  @override
  final postUrl = 'post/view/{post-id}';

  @override
  final searchQuery =
      'api/danbooru/find_posts/index.xml?tags={tags}&limit={post-limit}&page={page-id}';

  @override
  final suggestionQuery = 'api/internal/autocomplete?s={tag-part}';

  @override
  List<BooruParserType> get type => [
    BooruParserType.search,
    BooruParserType.suggestion,
  ];

  @override
  bool canParsePage(Response res) {
    final data = res.data;
    final rawString = data.toString();
    return data is String &&
        rawString.contains('<posts') &&
        rawString.contains('<tag ');
  }

  @override
  List<Post> parsePage(Server server, Response res) {
    final entries = BooruUtil.xmlEntries(res.data, 'tag', attributes: true);
    if (entries == null) throw BooruError.empty;
    return BooruUtil.distinct([
      for (final post in entries.whereType<Map<String, dynamic>>())
        BooruUtil.flatPost(server, post),
    ]);
  }

  @override
  bool canParseSuggestion(Response res) {
    try {
      Map<String, int>.from(res.data);
      return true;
    } catch (e) {
      return false;
    }
  }

  @override
  Set<Suggestion> parseSuggestion(Server server, Response res) {
    Map<String, int> counted = Map.from(res.data);
    return counted.entries
        .where((it) => it.value > 0)
        .map((it) => Suggestion(BooruUtil.decodeTag(it.key), it.value))
        .toSet();
  }
}
