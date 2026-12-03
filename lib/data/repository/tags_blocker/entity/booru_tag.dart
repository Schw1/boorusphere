import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hive_ce/hive.dart';

part 'booru_tag.freezed.dart';
part 'booru_tag.g.dart';

@freezed
abstract class BooruTag with _$BooruTag {
  @HiveType(typeId: 6, adapterName: 'BooruTagAdapter')
  const factory BooruTag({
    @HiveField(0, defaultValue: '') @Default('') String serverId,
    @HiveField(1, defaultValue: '') @Default('') String name,
  }) = _BooruTag;

  factory BooruTag.fromJson(Map<String, dynamic> json) =>
      _$BooruTagFromJson(json);
}

extension BooruTagsExt on Map<int, BooruTag> {
  /// Names of the tags blocked on the server [serverId]: those blocked
  /// everywhere and those blocked there.
  Set<String> blockedOn(String serverId) => {
    for (final tag in values)
      if (tag.serverId.isEmpty || tag.serverId == serverId) tag.name,
  };
}
