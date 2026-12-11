/// Palm rejection: tracks when the pen was last seen so touch (and the
/// mouse events Windows emulates after a pen lift) can be ignored while the
/// pen is hovering or down, plus a short grace period after it leaves.
class PenProximity {
  PenProximity({this.grace = const Duration(milliseconds: 500)});

  final Duration grace;

  Duration? _lastSeen;
  bool _down = false;

  /// Call for every stylus or inverted-stylus event, hover included.
  void penEvent(Duration timeStamp, {required bool down}) {
    _lastSeen = timeStamp;
    _down = down;
  }

  /// True while the pen is down, or was seen within [grace] of [timeStamp].
  bool isNear(Duration timeStamp) {
    if (_down) return true;
    final last = _lastSeen;
    return last != null && timeStamp - last <= grace;
  }
}
