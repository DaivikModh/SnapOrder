import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/owner/thali_templates_screen.dart';

void main() {
  group('Change 1 Localization Tests', () {
    test('English translations exist for Change 1 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('thali_templates'), 'Thali Templates');
      expect(l10n.translate('edit_menu'), 'Edit Menu');
      expect(l10n.translate('unpublish_menu'), 'Unpublish Menu');
      expect(l10n.translate('add_template'), 'Add Thali Template');
      expect(l10n.translate('unpublish_confirm').isNotEmpty, true);
    });

    test('Hindi translations exist for Change 1 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('thali_templates'), 'थाली टेम्पलेट');
      expect(l10n.translate('edit_menu'), 'मेनू संपादित करें');
      expect(l10n.translate('unpublish_menu'), 'मेनू अप्रकाशित करें');
      expect(l10n.translate('add_template'), 'थाली टेम्पलेट जोड़ें');
      expect(l10n.translate('unpublish_confirm').isNotEmpty, true);
    });

    test('Gujarati translations exist for Change 1 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('thali_templates'), 'થાળી ટેમ્પલેટ્સ');
      expect(l10n.translate('edit_menu'), 'મેનૂ સંપાદિત કરો');
      expect(l10n.translate('unpublish_menu'), 'મેનૂ અપ્રકાશિત કરો');
      expect(l10n.translate('add_template'), 'થાળી ટેમ્પલેટ ઉમેરો');
      expect(l10n.translate('unpublish_confirm').isNotEmpty, true);
    });
  });

  group('Change 1 ThaliTemplatesScreen Widget Test', () {
    testWidgets('ThaliTemplatesScreen renders empty state when no templates configured', (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
            ChangeNotifierProvider<OwnerProvider>(create: (_) => OwnerProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: ThaliTemplatesScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Thali Templates'), findsOneWidget);
      expect(find.text('Add Thali Template'), findsWidgets);
    });
  });
}
