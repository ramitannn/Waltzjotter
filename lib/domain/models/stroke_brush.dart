/// How a stroke is drawn. Saved pages store [code], so never renumber.
enum StrokeBrush {
  pen(1),
  pencil(2),
  marker(3),
  highlighter(4),
  crayon(5);

  const StrokeBrush(this.code);

  final int code;

  /// Whether fast movement thins the stroke, as a pencil or a highlighter
  /// skimming the page lays down less.
  bool get thinsWithSpeed => this == pencil || this == highlighter;

  /// Whether width ignores pen pressure (a felt chisel tip).
  bool get ignoresPressure => this == highlighter;

  static StrokeBrush? fromCode(int code) {
    for (final b in values) {
      if (b.code == code) return b;
    }
    return null;
  }
}
