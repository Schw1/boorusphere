import 'package:mime/mime.dart';
import 'package:path/path.dart';

extension StringExt on String {
  /// Of files whose extension says nothing, or that have none.
  static const unknownMimeType = 'application/octet-stream';

  String get mimeType {
    return lookupMimeType(fileName) ?? unknownMimeType;
  }

  /// File name of a URL. Some APIs (e.g. Monbooru) serve media from paths
  /// without an extension; their URLs carry the real name as `?name=`.
  String get fileName {
    final uri = toUri();
    final base = basename(uri.path);
    if (extension(base).isEmpty) {
      final name = uri.queryParameters['name'];
      if (name != null && name.isNotEmpty && !name.contains('/')) {
        return name;
      }
    }
    return base;
  }

  String get fileNameNoExt {
    return withoutExtension(fileName);
  }

  String get fileExt {
    return extension(fileName).replaceFirst('.', '');
  }

  Uri toUri() {
    return Uri.parse(this);
  }

  List<String> toWordList() => [
    for (final word in this.split(_whitespace))
      if (word.isNotEmpty) word,
  ];
}

final _whitespace = RegExp(r'\s+');
