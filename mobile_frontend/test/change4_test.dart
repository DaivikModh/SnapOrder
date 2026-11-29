import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/owner/reports_screen.dart';

void main() {
  group('Change 4 Localization Tests', () {
    test('English translations exist for Change 4 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('orders_for_date'), 'Orders for Date');
      expect(l10n.translate('select_date'), 'Select Date');
      expect(l10n.translate('change_date'), 'Change Date');
      expect(l10n.translate('no_orders_for_date'), 'No orders found for this date.');
      expect(l10n.translate('past_sales_summaries'), 'Daily Sales Summaries');
      expect(l10n.translate('retry'), 'Retry');
      expect(l10n.translate('failed_to_load_orders'), 'Failed to load orders for this date.');
      expect(l10n.translate('total_items'), 'Items');
    });

    test('Hindi translations exist for Change 4 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('orders_for_date'), 'दिनांक के ऑर्डर');
      expect(l10n.translate('select_date'), 'दिनांक चुनें');
      expect(l10n.translate('change_date'), 'दिनांक बदलें');
      expect(l10n.translate('no_orders_for_date'), 'इस दिनांक के लिए कोई ऑर्डर नहीं मिला।');
      expect(l10n.translate('past_sales_summaries'), 'दैनिक बिक्री सारांश');
      expect(l10n.translate('retry'), 'पुनः प्रयास करें');
      expect(l10n.translate('failed_to_load_orders'), 'इस दिनांक के ऑर्डर लोड करने में विफल।');
      expect(l10n.translate('total_items'), 'सामग्री');
    });

    test('Gujarati translations exist for Change 4 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('orders_for_date'), 'તારીખના ઓર્ડર');
      expect(l10n.translate('select_date'), 'તારીખ પસંદ કરો');
      expect(l10n.translate('change_date'), 'તારીખ બદલો');
      expect(l10n.translate('no_orders_for_date'), 'આ તારીખ માટે કોઈ ઓર્ડર મળ્યો નથી.');
      expect(l10n.translate('past_sales_summaries'), 'દૈનિક વેચાણ સારાંશ');
      expect(l10n.translate('retry'), 'ફરી પ્રયાસ કરો');
      expect(l10n.translate('failed_to_load_orders'), 'આ તારીખના ઓર્ડર લોડ કરવામાં નિષ્ફળ.');
      expect(l10n.translate('total_items'), 'વસ્તુઓ');
    });
  });

  group('Change 4 OwnerReportsScreen Widget Test', () {
    testWidgets('OwnerReportsScreen renders date selection bar and metrics', (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
            ChangeNotifierProvider<OwnerProvider>(create: (_) => OwnerProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: OwnerReportsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Daily Sales Reports'), findsWidgets);
      expect(find.text('Change Date'), findsOneWidget);
      expect(find.text('Gross Order Value'), findsOneWidget);
      expect(find.text('Collected Sales'), findsOneWidget);
    });
  });

  group('Change 4 Template Dropdown Overflow Fix Test', () {
    testWidgets('DropdownButtonFormField with isExpanded: true does not overflow on narrow mobile screens', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final items = [
        'Super Long Deluxe Punjabi Thali With Extra Butter Naan And Paneer Tikka Masala',
        'Gujarati Kathiyawadi Special Unlimited Lunch Thali Pack',
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: items[0],
                  items: items.map((item) {
                    return DropdownMenuItem<String>(
                      value: item,
                      child: Text(
                        item,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    );
                  }).toList(),
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
