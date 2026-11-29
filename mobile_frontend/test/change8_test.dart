import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/services/external_launch_service.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/customer_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/customer/customer_home_screen.dart';
import 'package:frontend/screens/customer/saved_addresses_screen.dart';
import 'package:frontend/screens/owner/daily_menu_screen.dart';
import 'package:frontend/widgets/address_form_dialog.dart';
import 'package:frontend/widgets/loading_dialog.dart';

void main() {
  group('Change 8 ExternalLaunchService Unit Tests', () {
    test('launchDialer returns false for null, empty or invalid number', () async {
      expect(await ExternalLaunchService.launchDialer(null), isFalse);
      expect(await ExternalLaunchService.launchDialer(''), isFalse);
      expect(await ExternalLaunchService.launchDialer('   '), isFalse);
      expect(await ExternalLaunchService.launchDialer('+'), isFalse);
      expect(await ExternalLaunchService.launchDialer('abc'), isFalse);
    });

    test('launchMaps returns false for invalid coordinates without address', () async {
      expect(await ExternalLaunchService.launchMaps(latitude: null, longitude: null, addressText: null), isFalse);
      expect(await ExternalLaunchService.launchMaps(latitude: 0, longitude: 0, addressText: ''), isFalse);
    });

    test('launchUpi returns false for invalid UPI ID or zero amount', () async {
      expect(await ExternalLaunchService.launchUpi(upiId: 'invalid-no-at', payeeName: 'Test', amount: 100), isFalse);
      expect(await ExternalLaunchService.launchUpi(upiId: 'rest@upi', payeeName: 'Test', amount: 0), isFalse);
      expect(await ExternalLaunchService.launchUpi(upiId: 'rest@upi', payeeName: 'Test', amount: -50), isFalse);
    });

    test('launchUpi formats valid parameters without crashing', () async {
      final res = await ExternalLaunchService.launchUpi(
        upiId: 'daivikmodh9@oksbi',
        payeeName: 'Cloud Kitchen',
        amount: 150.0,
        orderNote: 'SnapOrder Test',
      );
      // In unit test environment without real android intent-resolver, returns bool
      expect(res, isA<bool>());
    });
  });

  group('Change 8 AddressFormDialog Widget Tests', () {
    testWidgets('AddressFormDialog renders all input fields and sets initial values for editing', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddressFormDialog(
              addressToEdit: const {
                'id': 101,
                'recipient_name': 'Divyesh Patel',
                'phone': '9876543210',
                'address_line': 'Flat 402, Shivam Apts',
                'landmark': 'Near City Mall',
                'is_default': true,
              },
            ),
          ),
        ),
      );

      expect(find.text('Edit Delivery Address'), findsOneWidget);
      expect(find.text('Divyesh Patel'), findsOneWidget);
      expect(find.text('9876543210'), findsOneWidget);
      expect(find.text('Flat 402, Shivam Apts'), findsOneWidget);
      expect(find.text('Near City Mall'), findsOneWidget);
      expect(find.text('Update Address'), findsOneWidget);
    });

    testWidgets('AddressFormDialog validates required inputs when empty', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AddressFormDialog(),
          ),
        ),
      );

      expect(find.text('Add Delivery Address'), findsOneWidget);
      expect(find.text('Save Address'), findsOneWidget);

      // Tap Save without filling
      await tester.tap(find.text('Save Address'));
      await tester.pump();

      expect(find.text('Recipient name is required'), findsOneWidget);
      expect(find.text('Phone number is required'), findsOneWidget);
      expect(find.text('Address line is required'), findsOneWidget);
    });
  });

  group('Change 8 SavedAddressesScreen Widget Tests', () {
    testWidgets('SavedAddressesScreen renders empty state when no addresses', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CustomerProvider>(create: (_) => CustomerProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: SavedAddressesScreen(),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('No saved addresses'), findsOneWidget);
      expect(find.text('Add New Address'), findsOneWidget);
    });
  });

  group('Change 8 DailyMenuScreen Delete Draft Widget Tests', () {
    testWidgets('DailyMenuScreen renders Delete Draft button for draft menu', (tester) async {
      final ownerProvider = OwnerProvider();
      // Inject mock draft menu
      ownerProvider.setMenusForTesting([
        {
          'id': 99,
          'restaurant_id': 1,
          'status': 'draft',
          'is_published': false,
          'menu_date': DateTime.now().toIso8601String().split('T')[0],
          'name_en_snapshot': 'Special Punjabi Thali',
          'price': 150,
        }
      ]);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OwnerProvider>.value(value: ownerProvider),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: DailyMenuScreen(),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Special Punjabi Thali'), findsOneWidget);
      expect(find.text('Delete Draft'), findsOneWidget);
      expect(find.text('Publish Today’s Menu'), findsOneWidget);
    });
  });

  group('Change 8 LoadingDialog Widget Tests', () {
    testWidgets('LoadingDialog show and hide works smoothly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  LoadingDialog.show(context, message: 'Processing order...');
                },
                child: const Text('Show Loader'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Loader'));
      await tester.pump();

      expect(find.text('Processing order...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final BuildContext currentContext = tester.element(find.text('Processing order...'));
      LoadingDialog.hide(currentContext);
      await tester.pumpAndSettle();

      expect(find.text('Processing order...'), findsNothing);
    });
  });
}
