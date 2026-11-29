import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/providers/customer_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/owner/addons_management_screen.dart';

Widget createTestWidget(Widget child, {OwnerProvider? owner, CustomerProvider? customer}) {
  return MultiProvider(
    providers: [
      if (owner != null) ChangeNotifierProvider<OwnerProvider>.value(value: owner),
      if (customer != null) ChangeNotifierProvider<CustomerProvider>.value(value: customer),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('gu')],
      home: child,
    ),
  );
}

class FakeOwnerProvider extends OwnerProvider {
  final List<dynamic> _fakeCatalogue;
  FakeOwnerProvider(this._fakeCatalogue);

  @override
  List<dynamic> get catalogue => _fakeCatalogue;

  @override
  bool get isLoading => false;

  @override
  Future<void> loadCatalogue() async {}
}

void main() {
  group('Addon Pieces Tests', () {
    testWidgets('AddonsManagementScreen displays piece count in addon card', (tester) async {
      final fakeOwner = FakeOwnerProvider([
        {
          'id': 1,
          'name_en': 'Rotli',
          'price': 40,
          'pieces': 4,
          'is_visible': true,
          'is_active': true,
          'description_en': 'Fresh wheat rotli',
        },
        {
          'id': 2,
          'name_en': 'Papad',
          'price': 10,
          'pieces': 1,
          'is_visible': true,
          'is_active': true,
          'description_en': 'Crispy roasted',
        },
      ]);

      await tester.pumpWidget(createTestWidget(const AddonsManagementScreen(), owner: fakeOwner));
      await tester.pumpAndSettle();

      expect(find.text('Rotli'), findsOneWidget);
      expect(find.textContaining('for 4 pcs'), findsOneWidget);

      expect(find.text('Papad'), findsOneWidget);
      expect(find.textContaining('for 1 pc'), findsOneWidget);
    });

    testWidgets('AddonsManagementScreen dialog contains Pieces input field', (tester) async {
      final fakeOwner = FakeOwnerProvider([]);

      await tester.pumpWidget(createTestWidget(const AddonsManagementScreen(), owner: fakeOwner));
      await tester.pumpAndSettle();

      // Tap on + Add Add-on FAB
      final fab = find.byType(FloatingActionButton);
      expect(fab, findsOneWidget);
      await tester.tap(fab);
      await tester.pumpAndSettle();

      // Check for Pieces input field
      expect(find.text('Pieces (Quantity per serving)'), findsOneWidget);
      expect(find.text('e.g. 4 for 4 Rotlis, or 1 for Papad'), findsOneWidget);

      // Verify default value is 1
      expect(find.text('1'), findsOneWidget);
    });
  });
}
