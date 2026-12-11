/// How a stroke is drawn. Saved pages store [code], so never renumber.
enum StrokeBrush {
  pen(1),
  pencil(2);

  const StrokeBrush(this.code);

  final int code;

  static StrokeBrush? fromCode(int code) {
    for (final b in values) {
      if (b.code == code) return b;
    }
    return null;
  }
}
