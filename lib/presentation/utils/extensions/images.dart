import 'dart:async';

import 'package:boorusphere/presentation/utils/entity/pixel_size.dart';
import 'package:boorusphere/presentation/utils/extensions/post.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/widgets.dart';

extension ImageProviderExt on ImageProvider {
  /// This picture, scaled down while decoding so that no side is longer
  /// than [maxViewerSide], for pictures whose size isn't known before.
  /// Smaller ones stay as they are.
  ImageProvider get limitedForViewer => ResizeImage(
    this,
    width: maxViewerSide,
    height: maxViewerSide,
    policy: ResizeImagePolicy.fit,
  );

  Future<PixelSize> resolvePixelSize() {
    final completer = Completer<PixelSize>();
    final resolver = resolve(const ImageConfiguration());
    final onComplete = ImageStreamListener((image, synchronousCall) {
      completer.complete(
        PixelSize(width: image.image.width, height: image.image.height),
      );
    });
    resolver.addListener(onComplete);
    completer.future.whenComplete(() => resolver.removeListener(onComplete));
    return completer.future;
  }
}

extension ExtendedImageStateExt on ExtendedImageState {
  bool get isFailed => extendedImageLoadState == LoadState.failed;

  bool get isCompleted => extendedImageLoadState == LoadState.completed;
}
