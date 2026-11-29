import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/services/notification_service.dart';
import 'package:frontend/providers/admin_provider.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/customer_provider.dart';
import 'package:frontend/screens/admin/admin_home_screen.dart';
import 'package:frontend/screens/customer/customer_home_screen.dart';
import 'package:frontend/widgets/active_order_banner.dart';

void main() {
  group('Change 6 Localization Tests', () {
    test('English translations exist for Change 6 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('active_order'), isNotEmpty);
      expect(l10n.translate('active_orders'), isNotEmpty);
      expect(l10n.translate('view_active_order'), isNotEmpty);
      expect(l10n.translate('more_active_orders'), isNotEmpty);
      expect(l10n.translate('order_placed_badge'), isNotEmpty);
      expect(l10n.translate('order_number'), isNotEmpty);
    });

    test('Hindi translations exist for Change 6 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('active_order'), isNotEmpty);
      expect(l10n.translate('active_orders'), isNotEmpty);
      expect(l10n.translate('view_active_order'), isNotEmpty);
      expect(l10n.translate('more_active_orders'), isNotEmpty);
      expect(l10n.translate('order_placed_badge'), isNotEmpty);
      expect(l10n.translate('order_number'), isNotEmpty);
    });

    test('Gujarati translations exist for Change 6 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('active_order'), isNotEmpty);
      expect(l10n.translate('active_orders'), isNotEmpty);
      expect(l10n.translate('view_active_order'), isNotEmpty);
      expect(l10n.translate('more_active_orders'), isNotEmpty);
      expect(l10n.translate('order_placed_badge'), isNotEmpty);
      expect(l10n.translate('order_number'), isNotEmpty);
    });
  });

  group('Change 6 ActiveOrderBanner Widget Test', () {
    testWidgets('ActiveOrderBanner renders order details and responds to tap', (tester) async {
      bool tapped = false;

      final testOrder = {
        'id': 1042,
        'order_status': 'pending',
        'total_amount': 240.0,
        'payment_method': 'cash',
        'payment_status': 'pending',
        'items': [
          {'item_name_snapshot': 'Standard Gujarati Thali', 'quantity': 1},
        ],
      };

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
          ],
          home: Scaffold(
            body: ActiveOrderBanner(
              order: testOrder,
              totalActiveCount: 2,
              onTap: () {
                tapped = true;
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check order number
      expect(find.textContaining('1042'), findsOneWidget);

      // Check status badge
      expect(find.text('Awaiting Delivery'), findsOneWidget);

      // Check multi-order indicator (+1 more)
      expect(find.textContaining('+1'), findsOneWidget);

      // Check total amount
      expect(find.text('₹240'), findsOneWidget);

      // Tap banner
      await tester.tap(find.byType(ActiveOrderBanner));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });
  });

  group('Change 6 Profile-Only Logout Widget Tests', () {
    testWidgets('AdminHomeScreen has no Logout in Directory tab, but has Logout in Profile tab', (tester) async {
      final authProvider = AuthProvider();
      final adminProvider = AdminProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
            ChangeNotifierProvider<AdminProvider>.value(value: adminProvider),
          ],
          child: const MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
            ],
            home: AdminHomeScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In initial Directory tab, AppBar must NOT have Logout icon
      expect(find.byIcon(Icons.logout), findsNothing);

      // Tap Profile tab in bottom navigation bar
      await tester.tap(find.text('Profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In Profile tab, red Logout ListTile must be visible
      expect(find.byIcon(Icons.logout), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });

    testWidgets('CustomerHomeScreen has no Logout in top AppBar, but has Logout in Profile tab', (tester) async {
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

      // On initial tab (Today Menu), top AppBar must NOT have Logout icon
      expect(find.byIcon(Icons.logout), findsNothing);

      // Tap Profile tab in bottom navigation bar
      await tester.tap(find.text('Profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In Profile tab, scroll until Logout is visible and verify
      await tester.scrollUntilVisible(find.byIcon(Icons.logout), 50.0);
      expect(find.byIcon(Icons.logout), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });
  });

  group('Change 6 NotificationService Unit Tests', () {
    test('NotificationService records alert and cleans history', () async {
      final service = NotificationService.instance;
      service.clearHistory();

      expect(service.recentAlerts.isEmpty, isTrue);

      await service.showNotification(
        id: 999,
        title: 'Test Notification',
        body: 'Your meal is being prepared',
        payload: 'test',
      );

      expect(service.recentAlerts.length, 1);
      expect(service.recentAlerts.first.title, 'Test Notification');
      expect(service.recentAlerts.first.body, 'Your meal is being prepared');

      service.clearHistory();
      expect(service.recentAlerts.isEmpty, isTrue);
    });
  });
}
