import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('SnapOrder app launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SnapOrderApp());
    await tester.pumpAndSettle();

    expect(find.byType(SnapOrderApp), findsOneWidget);
  });
}
