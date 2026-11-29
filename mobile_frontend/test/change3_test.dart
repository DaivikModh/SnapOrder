import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/services/location_service.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/owner/daily_menu_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Change 3 Localization Tests', () {
    test('English translations exist for Change 3 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('location_access'), 'Location Access');
      expect(l10n.translate('enable_location'), 'Enable Location');
      expect(l10n.translate('location_enabled'), 'Location Enabled');
      expect(l10n.translate('location_denied'), 'Location Not Enabled');
      expect(l10n.translate('location_description'), isNotEmpty);
      expect(l10n.translate('location_settings_hint'), isNotEmpty);
      expect(l10n.translate('open_settings'), 'Open Settings');
      expect(l10n.translate('location_granted_msg'), isNotEmpty);
      expect(l10n.translate('location_denied_msg'), isNotEmpty);
      expect(l10n.translate('all_restaurants'), 'All Available Tiffin Services');
      expect(l10n.translate('location_unavailable_note'), isNotEmpty);
    });

    test('Hindi translations exist for Change 3 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('location_access'), isNotEmpty);
      expect(l10n.translate('enable_location'), isNotEmpty);
      expect(l10n.translate('location_enabled'), isNotEmpty);
      expect(l10n.translate('location_denied'), isNotEmpty);
      expect(l10n.translate('location_description'), isNotEmpty);
      expect(l10n.translate('location_settings_hint'), isNotEmpty);
      expect(l10n.translate('open_settings'), isNotEmpty);
      expect(l10n.translate('location_granted_msg'), isNotEmpty);
      expect(l10n.translate('location_denied_msg'), isNotEmpty);
      expect(l10n.translate('all_restaurants'), isNotEmpty);
      expect(l10n.translate('location_unavailable_note'), isNotEmpty);
    });

    test('Gujarati translations exist for Change 3 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('location_access'), isNotEmpty);
      expect(l10n.translate('enable_location'), isNotEmpty);
      expect(l10n.translate('location_enabled'), isNotEmpty);
      expect(l10n.translate('location_denied'), isNotEmpty);
      expect(l10n.translate('location_description'), isNotEmpty);
      expect(l10n.translate('location_settings_hint'), isNotEmpty);
      expect(l10n.translate('open_settings'), isNotEmpty);
      expect(l10n.translate('location_granted_msg'), isNotEmpty);
      expect(l10n.translate('location_denied_msg'), isNotEmpty);
      expect(l10n.translate('all_restaurants'), isNotEmpty);
      expect(l10n.translate('location_unavailable_note'), isNotEmpty);
    });
  });

  group('LocationService Tests', () {
    test('Initial permission state is notDetermined', () async {
      final service = LocationService();
      await service.init();
      expect(service.currentState, LocationPermissionState.notDetermined);
      expect(service.currentLocation, isNull);
    });

    test('requestPermission updates state to granted and sets location', () async {
      final service = LocationService();
      final result = await service.requestPermission();
      expect(result, LocationPermissionState.granted);
      expect(service.currentState, LocationPermissionState.granted);
      expect(service.currentLocation, isNotNull);
      expect(service.currentLocation!.latitude, 23.0225);
      expect(service.currentLocation!.longitude, 72.5714);
    });

    test('Simulated denial updates state to denied', () async {
      final service = LocationService();
      final result = await service.requestPermission(simulateDenial: true);
      expect(result, LocationPermissionState.denied);
      expect(service.currentState, LocationPermissionState.denied);
    });
  });

  group('Owner DailyMenuScreen Change 3 Widget Tests', () {
    testWidgets('Pending orders are absent and Add-ons & Templates buttons are present', (tester) async {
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
            home: DailyMenuScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Feature 1: "Awaiting Delivery" is NOT present on the Menu screen
      expect(find.text('Awaiting Delivery'), findsNothing);
      expect(find.byIcon(Icons.delivery_dining), findsNothing);

      // Feature 3: Extra Add-ons and Thali Templates buttons ARE present on the Menu screen
      expect(find.text('Extra Add-ons'), findsOneWidget);
      expect(find.text('Thali Templates'), findsWidgets); // one in appbar tooltip/action, one in body button
      expect(find.byIcon(Icons.food_bank), findsOneWidget);
      expect(find.text('Kitchen & Menu Tools'), findsOneWidget);
    });
  });
}
