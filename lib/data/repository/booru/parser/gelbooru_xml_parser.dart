import 'package:boorusphere/data/repository/booru/entity/booru_error.dart';
import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/utils/booru_util.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/presentation/provider/booru/suggestion_state.dart';
import 'package:deep_pick/deep_pick.dart';
import 'package:dio/dio.dart';

class GelbooruXmlParser extends BooruParser {
  @override
  final id = 'Gelbooru.xml';

  @override
  final searchQuery =
      'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}';

  @override
  final suggestionQuery =
      'index.php?page=dapi&s=tag&q=index&name_pattern=%{tag-part}%&orderby=count&limit={post-limit}';

  @override
  final postUrl = 'index.php?page=post&s=view&id={post-id}';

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
        rawString.contains('<?xml') &&
        rawString.contains('<posts ') &&
        rawString.contains('<post>') &&
        rawString.contains('<file_url>');
  }

  @override
  List<Post> parsePage(Server server, Response res) {
    final entries = BooruUtil.xmlEntries(res.data, 'post', attributes: false);
    if (entries == null) throw BooruError.empty;
    return BooruUtil.distinct([
      for (final post in entries.whereType<Map<String, dynamic>>())
        BooruUtil.flatPost(server, post),
    ]);
  }

  @override
  bool canParseSuggestion(Response res) {
    final data = res.data;
    final rawString = data.toString();
    return data is String &&
        rawString.contains('<?xml') &&
        rawString.contains('<tags') &&
        rawString.contains('<tag>') &&
        rawString.contains('<name>');
  }

  @override
  Set<Suggestion> parseSuggestion(Server server, Response res) {
    final entries = BooruUtil.xmlEntries(res.data, 'tag', attributes: false);
    if (entries == null) throw StateError('no tags');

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
