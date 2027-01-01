import 'dart:ui' as ui;

import 'package:boorusphere/data/repository/booru/entity/post.dart';
import 'package:boorusphere/presentation/utils/entity/pixel_size.dart';
import 'package:boorusphere/presentation/utils/extensions/images.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _post = Post(
  id: 1,
  originalFile: 'https://x/original.png',
  sampleFile: 'https://x/sample.jpg',
  width: 12000,
  height: 8000,
  sampleWidth: 850,
  sampleHeight: 567,
);

void main() {
  test('the viewer shows the sample unless the original is asked for', () {
    expect(_post.viewerUrl(loadOriginal: false), _post.sampleFile);
    expect(_post.viewerUrl(loadOriginal: true), _post.originalFile);
  });

  test('archives always show their cover, never the .cbz', () {
    final archive = _post.copyWith(
      originalFile: 'https://x/book.cbz',
      sampleFile: 'https://x/cover.webp',
      pageCount: 30,
    );
    expect(archive.viewerUrl(loadOriginal: true), 'https://x/cover.webp');
  });

  test('a .zip original (Danbooru API) is not a picture either', () {
    final zip = _post.copyWith(originalFile: 'https://x/file/7.zip');
    expect(zip.viewerUrl(loadOriginal: true), _post.sampleFile);
  });

  test('an original without an extension is still tried', () {
    final unnamed = _post.copyWith(originalFile: 'https://x/file/7');
    expect(unnamed.viewerUrl(loadOriginal: true), 'https://x/file/7');
  });

  testWidgets('pictures of unknown size are limited while decoding', (
    tester,
  ) async {
    Future<PixelSize> decoded(int width, int height) async {
      final image = await createTestImage(width: width, height: height);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      return MemoryImage(
        png!.buffer.asUint8List(),
      ).limitedForViewer.resolvePixelSize();
    }

    await tester.runAsync(() async {
      final tall = await decoded(10, maxViewerSide * 2);
      expect((tall.width, tall.height), (5, maxViewerSide));
      final small = await decoded(40, 30);
      expect((small.width, small.height), (40, 30));
    });
  });

  test('a huge original is scaled to the limit, keeping its shape', () {
    final size = _post.viewerDecodeSize(_post.originalFile)!;
    expect(size.width, maxViewerSide);
    expect(size.height, 2731);
  });

  test('portrait originals are limited by their height', () {
    final tall = _post.copyWith(width: 3000, height: 20000);
    final size = tall.viewerDecodeSize(tall.originalFile)!;
    expect(size.height, maxViewerSide);
    expect(size.width, 614);
  });

  test('pictures within the limit and unknown sizes are left alone', () {
    expect(_post.viewerDecodeSize(_post.sampleFile), isNull);
    expect(
      _post
          .copyWith(width: 4096, height: 3000)
          .viewerDecodeSize(_post.originalFile),
      isNull,
    );
    expect(
      _post
          .copyWith(width: -1, height: -1)
          .viewerDecodeSize(_post.originalFile),
      isNull,
    );
    expect(_post.viewerDecodeSize('https://x/other.png'), isNull);
  });
}
