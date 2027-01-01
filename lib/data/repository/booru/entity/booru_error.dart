enum BooruError {
  /// No (more) results.
  empty,

  /// The search itself contains a blocked tag.
  tagsBlocked,

  /// Several pages in a row had nothing to show: only blocked posts, or
  /// ones that are already there. There may be more behind them.
  nothingNew,
}
