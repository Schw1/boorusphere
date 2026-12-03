import 'package:flutter/painting.dart';

extension IntExt on int {
  /// A percentage as a fraction: 25 -> 0.25.
  double get ratio => this / 100;
}

extension DoubleExt on double {
  /// A fraction as a percentage: 0.25 -> 25.
  int get percentage => (100 * this).round();
}

extension ImageChunkEventExt on ImageChunkEvent {
  /// Share of the image loaded so far, null while the size is unknown.
  double? get progressRatio => switch (expectedTotalBytes) {
    final total? => cumulativeBytesLoaded / total,
    null => null,
  };

  int? get progressPercentage => progressRatio?.percentage;
}
