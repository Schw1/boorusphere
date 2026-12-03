import 'package:boorusphere/utils/extensions/string.dart';
import 'package:deep_pick/deep_pick.dart';

extension PickExt on Pick {
  /// The non-empty strings of a list.
  List<String> asStringList() => [
    for (final it in asListOrEmpty((r) => r.asStringOrNull() ?? ''))
      if (it.isNotEmpty) it,
  ];

  /// The words of a string.
  List<String> toWordList() => asStringOrNull()?.toWordList() ?? const [];
}
