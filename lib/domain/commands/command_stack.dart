import 'package:waltzjotter/domain/commands/command.dart';

/// Undo and redo history. Any new edit clears the redo side.
class CommandStack {
  CommandStack({this.limit = 500});

  /// Oldest edits are dropped beyond this many.
  final int limit;

  final List<Command> _done = [];
  final List<Command> _undone = [];

  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Applies [command] and records it.
  void execute(Command command) {
    command.apply();
    record(command);
  }

  /// Records a [command] whose effect has already happened, such as a
  /// stroke drawn live or an erase gesture.
  void record(Command command) {
    _done.add(command);
    if (_done.length > limit) _done.removeAt(0);
    _undone.clear();
  }

  bool undo() {
    if (_done.isEmpty) return false;
    final c = _done.removeLast()..revert();
    _undone.add(c);
    return true;
  }

  bool redo() {
    if (_undone.isEmpty) return false;
    final c = _undone.removeLast()..apply();
    _done.add(c);
    return true;
  }

  void clear() {
    _done.clear();
    _undone.clear();
  }
}
