import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_util.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:deep_pick/deep_pick.dart';
import 'package:dio/dio.dart';

class MoebooruJsonParser extends BooruParser {
  @override
  final id = 'Moebooru.json';

  @override
  final searchQuery = 'post.json?tags={tags}&page={page-id}&limit={post-limit}';

  @override
  final suggestionQuery =
      'tag.json?name=*{tag-part}*&order=count&limit={post-limit}';

  @override
  final postUrl = 'post/show/{post-id}';

  @override
  List<BooruParserType> get type => [
    BooruParserType.search,
    BooruParserType.suggestion,
  ];

  @override
  bool canParsePage(Response res) {
    final data = res.data;
    final rawString = data.toString();
    return data is List && rawString.contains('preview_url');
  }

  @override
  List<Post> parsePage(Server server, Response res) {
    final entries = List.from(res.data);
    return BooruUtil.distinct([
      for (final post in entries.whereType<Map<String, dynamic>>())
        BooruUtil.flatPost(server, post),
    ]);
  }

  @override
  bool canParseSuggestion(Response res) {
    final data = res.data;
    final rawString = data.toString();
    return data is List &&
        rawString.contains('name') &&
        rawString.contains('count');
  }

  @override
  Set<Suggestion> parseSuggestion(Server server, Response res) {
    final entries = List.from(res.data);
    final result = <Suggestion>{};
    for (final Map<String, dynamic> entry in entries) {
      final tag = pick(entry, 'name').asStringOrNull() ?? '';
      final postCount = pick(entry, 'count').asIntOrNull() ?? 0;
      if (postCount > 0 && tag.isNotEmpty) {
        result.add(Suggestion(BooruUtil.decodeTag(tag), postCount));
      }
    }

    return result;
  }
}
