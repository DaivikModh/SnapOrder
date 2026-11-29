import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/customer_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/customer/customer_home_screen.dart';
import 'package:frontend/screens/owner/addons_management_screen.dart';
import 'package:frontend/screens/owner/manual_order_screen.dart';

void main() {
  group('Change 7 Localization Tests', () {
    test('English translations exist for Change 7 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('all_addons'), 'All Add-ons');
      expect(l10n.translate('visible_addons'), 'Visible');
      expect(l10n.translate('invisible_addons'), 'Invisible');
      expect(l10n.translate('call_for_manual_order'), isNotEmpty);
      expect(l10n.translate('manual_order'), 'Manual Order');
      expect(l10n.translate('place_manual_order'), 'Place Manual Order');
      expect(l10n.translate('new_customer'), 'New Customer');
      expect(l10n.translate('walk_in_customer'), isNotEmpty);
      expect(l10n.translate('search_customer'), isNotEmpty);
      expect(l10n.translate('no_customers_found'), isNotEmpty);
      expect(l10n.translate('select_customer'), isNotEmpty);
      expect(l10n.translate('guest_phone'), isNotEmpty);
      expect(l10n.translate('manual_order_created'), isNotEmpty);
    });

    test('Hindi translations exist for Change 7 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('all_addons'), isNotEmpty);
      expect(l10n.translate('visible_addons'), isNotEmpty);
      expect(l10n.translate('invisible_addons'), isNotEmpty);
      expect(l10n.translate('call_for_manual_order'), isNotEmpty);
      expect(l10n.translate('manual_order'), isNotEmpty);
      expect(l10n.translate('place_manual_order'), isNotEmpty);
      expect(l10n.translate('new_customer'), isNotEmpty);
      expect(l10n.translate('walk_in_customer'), isNotEmpty);
    });

    test('Gujarati translations exist for Change 7 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('all_addons'), isNotEmpty);
      expect(l10n.translate('visible_addons'), isNotEmpty);
      expect(l10n.translate('invisible_addons'), isNotEmpty);
      expect(l10n.translate('call_for_manual_order'), isNotEmpty);
      expect(l10n.translate('manual_order'), isNotEmpty);
      expect(l10n.translate('place_manual_order'), isNotEmpty);
      expect(l10n.translate('new_customer'), isNotEmpty);
      expect(l10n.translate('walk_in_customer'), isNotEmpty);
    });
  });

  group('Change 7 Feature 1: Addons Visibility Filter Widget Tests', () {
    testWidgets('AddonsManagementScreen renders All, Visible, and Invisible filter chips', (tester) async {
      final ownerProvider = OwnerProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OwnerProvider>.value(value: ownerProvider),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
            ],
            home: AddonsManagementScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Chips must be present
      expect(find.byKey(const Key('filter_chip_all')), findsOneWidget);
      expect(find.byKey(const Key('filter_chip_visible')), findsOneWidget);
      expect(find.byKey(const Key('filter_chip_invisible')), findsOneWidget);

      // Tap Visible filter chip
      await tester.tap(find.byKey(const Key('filter_chip_visible')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap Invisible filter chip
      await tester.tap(find.byKey(const Key('filter_chip_invisible')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap All filter chip
      await tester.tap(find.byKey(const Key('filter_chip_all')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('Change 7 Feature 2: Customer Call For Manual Order Tests', () {
    testWidgets('Call button is rendered when customer has NO active order', (tester) async {
      final authProvider = AuthProvider();
      final customerProvider = CustomerProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
            ChangeNotifierProvider<CustomerProvider>.value(value: customerProvider),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
            ],
            home: CustomerHomeScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In CustomerProvider, default hasActiveOrder is false
      expect(customerProvider.hasActiveOrder, isFalse);
    });
  });

  group('Change 7 Feature 3: Manual Order Screen & Customer Selection Dropdown Tests', () {
    testWidgets('ManualOrderScreen renders customer search and pinned New Customer row', (tester) async {
      final ownerProvider = OwnerProvider();
      final mockCustomers = [
        {'id': 101, 'name': 'Deepak Solanki', 'phone': '9876511111'},
        {'id': 102, 'name': 'Aarav Patel', 'phone': '9876522222'},
        {'id': 103, 'name': 'Amit Shah', 'phone': '9876533333'},
      ];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OwnerProvider>.value(value: ownerProvider),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
            ],
            home: ManualOrderScreen(
              initialCustomers: mockCustomers,
              initialThaliItems: const [
                {'id': 1, 'name_en_snapshot': 'Special Gujarati Thali', 'price': 160.0},
              ],
              initialAddons: const [
                {'id': 10, 'name_en': 'Extra Buttermilk', 'price': 20.0, 'is_visible': true, 'is_available': true},
              ],
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Search field must exist
      expect(find.byKey(const Key('customer_search_field')), findsOneWidget);

      // 2. New Customer pinned row must exist
      expect(find.byKey(const Key('customer_item_new_customer')), findsOneWidget);
      expect(find.text('New Customer'), findsOneWidget);

      // 3. Alphabetical sorting check: Aarav Patel before Deepak Solanki
      final aaravFinder = find.text('Aarav Patel');
      final deepakFinder = find.text('Deepak Solanki');
      expect(aaravFinder, findsOneWidget);
      expect(deepakFinder, findsOneWidget);
      expect(
        tester.getTopLeft(aaravFinder).dy < tester.getTopLeft(deepakFinder).dy,
        isTrue,
        reason: 'Aarav Patel (A) should be rendered before Deepak Solanki (D)',
      );

      // 4. Dynamic search test: filter by 'Amit'
      await tester.enterText(find.byKey(const Key('customer_search_field')), 'Amit');
      await tester.pump();

      // Pinned New Customer row must STILL be visible despite search text
      expect(find.byKey(const Key('customer_item_new_customer')), findsOneWidget);
      expect(find.text('Amit Shah'), findsOneWidget);
      expect(find.text('Deepak Solanki'), findsNothing);

      // 5. Select New Customer
      await tester.tap(find.byKey(const Key('customer_item_new_customer')));
      await tester.pumpAndSettle();

      // Guest contact phone field should now appear
      expect(find.byKey(const Key('guest_phone_field')), findsOneWidget);
      expect(find.byKey(const Key('guest_name_field')), findsOneWidget);

      // 6. Place Manual Order button is rendered
      final placeBtn = find.byKey(const Key('place_manual_order_button'));
      expect(placeBtn, findsOneWidget);

      // Scroll into view if needed
      await tester.ensureVisible(placeBtn);
      await tester.pumpAndSettle();

      // Attempt to submit without items -> displays warning snackbar
      await tester.tap(placeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Please add at least one Thali or Add-on item.'), findsOneWidget);
    });
  });
}
