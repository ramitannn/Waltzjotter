import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/data/services/window_caption.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sends colour and mode once per change', () async {
    final calls = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('waltzjotter/window'), (
          call,
        ) async {
          calls.add([call.method, call.arguments]);
          return null;
        });

    await WindowCaption.set(0xFFFFFFFF, dark: false);
    await WindowCaption.set(0xFFFFFFFF, dark: false);
    await WindowCaption.set(0xFF2C2C2E, dark: true);

    expect(calls, [
      [
        'setCaption',
        {'color': 0xFFFFFFFF, 'dark': false},
      ],
      [
        'setCaption',
        {'color': 0xFF2C2C2E, 'dark': true},
      ],
    ]);
  });
}
