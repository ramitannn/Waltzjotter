/// The interface type scale. Every font size picks one of these, so
/// screens share one rhythm instead of near-miss sizes.
abstract final class TextSize {
  /// Badges, counts, key hints.
  static const double tiny = 11;

  /// Dates, captions, group labels.
  static const double meta = 12;

  /// Lists, menus, buttons, body copy.
  static const double ui = 13;

  /// Emphasised interface text.
  static const double large = 14;

  /// Lead lines in dialogs and empty states.
  static const double lead = 16;

  /// Page titles: large and bold with tight tracking, as Apple's.
  static const double title = 24;
}
