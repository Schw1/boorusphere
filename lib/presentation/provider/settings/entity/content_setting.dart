import 'package:freezed_annotation/freezed_annotation.dart';

part 'content_setting.freezed.dart';

@freezed
abstract class ContentSetting with _$ContentSetting {
  const factory ContentSetting({
    @Default(true) bool blurExplicit,
    @Default(false) bool blurTimelineOnly,
    @Default(false) bool loadOriginal,
    @Default(false) bool videoMuted,

    /// Versions of a picture are one tile, also in searches.
    @Default(false) bool collapseVariants,
  }) = _ContentSetting;
}
