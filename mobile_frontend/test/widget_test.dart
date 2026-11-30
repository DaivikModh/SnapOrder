import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('Dream Thali app launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const DreamThaliApp());
    await tester.pumpAndSettle();

    expect(find.byType(DreamThaliApp), findsOneWidget);
  });
}
