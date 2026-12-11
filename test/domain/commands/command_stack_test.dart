import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/domain/commands/command.dart';
import 'package:waltzjotter/domain/commands/command_stack.dart';

class _Append implements Command {
  _Append(this.log, this.value);

  final List<int> log;
  final int value;

  @override
  void apply() => log.add(value);

  @override
  void revert() => log.removeLast();
}

void main() {
  group('CommandStack', () {
    test('execute applies; undo and redo invert it', () {
      final log = <int>[];
      final stack = CommandStack()..execute(_Append(log, 1));
      expect(log, [1]);
      expect(stack.undo(), isTrue);
      expect(log, isEmpty);
      expect(stack.redo(), isTrue);
      expect(log, [1]);
    });

    test('record does not apply', () {
      final log = <int>[7];
      final stack = CommandStack()..record(_Append(log, 7));
      expect(log, [7]);
      stack.undo();
      expect(log, isEmpty);
    });

    test('a new edit clears redo', () {
      final log = <int>[];
      final stack = CommandStack()
        ..execute(_Append(log, 1))
        ..undo()
        ..execute(_Append(log, 2));
      expect(stack.canRedo, isFalse);
      expect(log, [2]);
    });

    test('undo and redo on empty stacks do nothing', () {
      final stack = CommandStack();
      expect(stack.undo(), isFalse);
      expect(stack.redo(), isFalse);
    });

    test('drops the oldest edits beyond the limit', () {
      final log = <int>[];
      final stack = CommandStack(limit: 2)
        ..execute(_Append(log, 1))
        ..execute(_Append(log, 2))
        ..execute(_Append(log, 3));
      expect(stack.undo(), isTrue);
      expect(stack.undo(), isTrue);
      expect(stack.undo(), isFalse);
      expect(log, [1]);
    });
  });
}
