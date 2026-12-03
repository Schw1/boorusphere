import 'dart:convert';

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/data/repository/booru/utils/file_md5.dart';
import 'package:boorusphere/data/repository/server/entity/server.dart';
import 'package:boorusphere/utils/extensions/pick.dart';
import 'package:deep_pick/deep_pick.dart';
import 'package:html_unescape/html_unescape_small.dart';
import 'package:path/path.dart' as path;
import 'package:xml2json/xml2json.dart';

class BooruUtil {
  /// [posts] that could be read (not null), each id once: the first one.
  static List<Post> distinct(Iterable<Post?> posts) {
    final ids = <int>{};
    return [
      for (final post in posts)
        if (post != null && ids.add(post.id)) post,
    ];
  }

  /// A post in the flat format several boorus share (Gelbooru, Safebooru,
  /// Moebooru, Shimmie): `file_url`, `sample_url`, `preview_url`, `tags`,
  /// the sizes, `rating`, `source`, `score`, `parent_id`, `has_children`
  /// and the md5 in [md5Key]. Null without a file or a size.
  static Post? flatPost(
    Server server,
    Map<String, dynamic> post, {
    String md5Key = 'md5',
  }) {
    final id = pick(post, 'id').asIntOrNull() ?? -1;
    final originalFile = pick(post, 'file_url').asStringOrNull() ?? '';
    final sampleFile = pick(post, 'sample_url').asStringOrNull() ?? '';
    final previewFile = pick(post, 'preview_url').asStringOrNull() ?? '';
    final width = pick(post, 'width').asIntOrNull() ?? -1;
    final height = pick(post, 'height').asIntOrNull() ?? -1;
    if (originalFile.isEmpty || previewFile.isEmpty) return null;
    if (width <= 0 || height <= 0) return null;
    final rating = pick(post, 'rating').asStringOrNull() ?? 'q';
    return Post(
      id: id,
      originalFile: normalizeUrl(server, originalFile),
      sampleFile: normalizeUrl(server, sampleFile),
      previewFile: normalizeUrl(server, previewFile),
      tags: pick(post, 'tags').toWordList().map(decodeTag).toList(),
      width: width,
      height: height,
      sampleWidth: pick(post, 'sample_width').asIntOrNull() ?? -1,
      sampleHeight: pick(post, 'sample_height').asIntOrNull() ?? -1,
      previewWidth: pick(post, 'preview_width').asIntOrNull() ?? -1,
      previewHeight: pick(post, 'preview_height').asIntOrNull() ?? -1,
      serverId: server.id,
      postUrl: server.postUrlOf(id),
      rateValue: rating.isEmpty ? 'q' : rating,
      source: pick(post, 'source').asStringOrNull() ?? '',
      score: pick(post, 'score').asIntOrNull() ?? 0,
      md5: FileMd5.normalize(pick(post, md5Key).asStringOrNull()),
      parentId: parentIdOf(pick(post, 'parent_id').value),
      hasChildren: isTrue(pick(post, 'has_children').value),
    );
  }

  /// The elements named [name] under the root of [xml], as maps: their
  /// child elements ([attributes] false) or their attributes (true) as
  /// keys. Null when there are none.
  static List<dynamic>? xmlEntries(
    String xml,
    String name, {
    required bool attributes,
  }) {
    final converter = Xml2Json()..parse(xml.replaceAll('\\', ''));
    final dynamic data = jsonDecode(
      attributes ? converter.toGData() : converter.toParker(),
    );
    final dynamic root = data.values.first;
    if (!root.keys.contains(name)) return null;
    final dynamic entries = root[name];
    if (entries is Map) return [entries];
    if (entries is List) return entries;
    return null;
  }

  /// A parent post id from the API (int, numeric string, '' or null);
  /// 0 when there is none.
  static int parentIdOf(Object? value) {
    final id = value is num ? value.toInt() : int.tryParse('${value ?? ''}');
    return id != null && id > 0 ? id : 0;
  }

  /// A yes/no flag from the API: `true`, `"true"`, `1` or `"1"`.
  static bool isTrue(Object? value) =>
      value == true ||
      value == 1 ||
      '$value'.toLowerCase() == 'true' ||
      value == '1';

  static String normalizeUrl(Server server, String urlString) {
    if (urlString.isEmpty) {
      // wtf are you doing here
      return '';
    }
    try {
      final uri = Uri.parse(urlString);
      if (uri.hasScheme && uri.hasAuthority && uri.hasAbsolutePath) {
        // valid url, there's nothing to do
        return urlString;
      }

      final apiAddr = Uri.parse(server.apiAddress);
      final scheme = apiAddr.scheme == 'https' ? Uri.https : Uri.http;

      if (!uri.hasScheme) {
        final cpath = path.Context(style: path.Style.url);
        final newAuth = uri.hasAuthority ? uri.authority : apiAddr.authority;
        final newPath = cpath.join(apiAddr.path, uri.path);
        final newQuery = uri.hasQuery ? uri.queryParametersAll : null;
        final newUri = scheme(newAuth, newPath, newQuery);
        return newUri.toString();
      }

      // nothing we can do when there's no authority and path at all
      return '';
    } catch (e) {
      return '';
    }
  }

  static final _unescape = HtmlUnescape();

  static String decodeTag(String str) {
    try {
      final unescaped = _unescape.convert(str);
      return Uri.decodeQueryComponent(unescaped);
    } on ArgumentError {
      return str;
    }
  }
}
