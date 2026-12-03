import 'package:boorusphere/utils/extensions/string.dart';

enum PostType { video, photo, unsupported }

class Content {
  const Content({required this.type, required this.url});

  final PostType type;
  final String url;

  bool get isPhoto => type == PostType.photo;
  bool get isVideo => type == PostType.video;
  bool get isUnsupported => type == PostType.unsupported;
}

extension ContentExt on String {
  Content asContent() {
    final mime = mimeType;
    final type = mime.startsWith('video')
        ? PostType.video
        : mime.startsWith('image')
        ? PostType.photo
        : PostType.unsupported;
    return Content(type: type, url: this);
  }
}
