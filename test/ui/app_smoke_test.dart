import 'package:flutter_test/flutter_test.dart';
import 'package:waltzjotter/app/waltzjotter_app.dart';

void main() {
  testWidgets('app boots', (tester) async {
    await tester.pumpWidget(const WaltzjotterApp());
    expect(find.text('Clear'), findsOneWidget);
  });
}
