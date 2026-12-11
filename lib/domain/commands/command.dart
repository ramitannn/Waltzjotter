/// An undoable edit. [apply] and [revert] must be exact inverses.
abstract interface class Command {
  void apply();
  void revert();
}
