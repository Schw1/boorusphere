import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';

part 'booru_rating.g.dart';

@HiveType(typeId: 7, adapterName: 'BooruRatingAdapter')
enum BooruRating {
  @HiveField(0)
  all,
  @HiveField(1)
  safe,
  @HiveField(2)
  questionable,
  @HiveField(4)
  sensitive,
  @HiveField(3)
  explicit;

  String describe(BuildContext context) => switch (this) {
    BooruRating.safe => context.t.rating.safe,
    BooruRating.questionable => context.t.rating.questionable,
    BooruRating.explicit => context.t.rating.explicit,
    BooruRating.sensitive => context.t.rating.sensitive,
    BooruRating.all => '',
  };

  bool get isExplicit => this == BooruRating.explicit;

  static BooruRating parse(String metadata) => switch (metadata) {
    'sensitive' => BooruRating.sensitive,
    'explicit' || 'e' => BooruRating.explicit,
    'safe' || 's' => BooruRating.safe,
    _ => BooruRating.questionable,
  };

  static BooruRating fromName(String name) =>
      BooruRating.values.asNameMap()[name] ?? BooruRating.safe;
}
