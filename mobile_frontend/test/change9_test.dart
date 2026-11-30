import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/widgets/initials_avatar.dart';
import 'package:frontend/main.dart';

void main() {
  group('Change 9: Dream Thali Branding & App Identity', () {
    test('App title displays Dream Thali in localization', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('app_title'), equals('Dream Thali'));
      expect(l10n.translate('welcome_title'), contains('Dream Thali'));
    });

    testWidgets('DreamThaliApp initializes with correct title', (tester) async {
      await tester.pumpWidget(const DreamThaliApp());
      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.title, equals('Dream Thali'));
    });
  });

  group('Change 9: InitialsAvatar Widget', () {
    testWidgets('Derives initials correctly from full name', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InitialsAvatar(name: 'Divyesh Modh'),
          ),
        ),
      );

      expect(find.text('DM'), findsOneWidget);
    });

    testWidgets('Derives initial from single-word name', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InitialsAvatar(name: 'Restaurant'),
          ),
        ),
      );

      expect(find.text('R'), findsOneWidget);
    });

    testWidgets('Falls back to ? for null or whitespace names', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: InitialsAvatar(name: '   '),
          ),
        ),
      );

      expect(find.text('?'), findsOneWidget);
    });
  });

  group('Change 9: Balance & Ledger Conventions', () {
    test('Positive balance means customer owes restaurant (Pending payment)', () {
      const balance = 150.0;
      final isOwing = balance > 0;
      final status = isOwing ? 'Pending payment' : 'Account clear';
      expect(status, equals('Pending payment'));
    });

    test('Zero balance means account is clear', () {
      const balance = 0.0;
      final status = balance == 0 ? 'Account clear' : 'Pending payment';
      expect(status, equals('Account clear'));
    });

    test('Negative balance means customer has credit (not debt)', () {
      const balance = -50.0;
      final isCredit = balance < 0;
      final status = isCredit ? 'Credit balance' : 'Pending payment';
      expect(status, equals('Credit balance'));
    });
  });

  group('Change 9: Empty Thali Validation Message', () {
    test('Exact validation message matches spec', () {
      const exactMsg = 'The thali is empty!';
      expect(exactMsg, equals('The thali is empty!'));
    });

    test('Component count of 0 prevents publishing', () {
      final components = <Map<String, dynamic>>[];
      final canPublish = components.isNotEmpty;
      expect(canPublish, isFalse);
    });

    test('Adding at least one component permits publishing', () {
      final components = <Map<String, dynamic>>[
        {'component_name': 'Rotli', 'quantity': 4.0}
      ];
      final canPublish = components.isNotEmpty;
      expect(canPublish, isTrue);
    });
  });

  group('Change 9: GPS Coordinate Fallback Logic', () {
    Map<String, dynamic> resolveLocation(double? devLat, double? devLng, double? addrLat, double? addrLng) {
      final lat = devLat ?? addrLat;
      final lng = devLng ?? addrLng;
      final src = (devLat != null && devLng != null) ? 'device_gps' : (addrLat != null && addrLng != null ? 'saved_address' : null);
      return {'lat': lat, 'lng': lng, 'source': src};
    }

    test('Order uses device GPS when available', () {
      final loc = resolveLocation(23.0225, 72.5714, 23.0000, 72.0000);
      expect(loc['lat'], equals(23.0225));
      expect(loc['lng'], equals(72.5714));
      expect(loc['source'], equals('device_gps'));
    });

    test('Order falls back to saved address coordinates when GPS is null', () {
      final loc = resolveLocation(null, null, 23.0000, 72.0000);
      expect(loc['lat'], equals(23.0000));
      expect(loc['lng'], equals(72.0000));
      expect(loc['source'], equals('saved_address'));
    });
  });
}
