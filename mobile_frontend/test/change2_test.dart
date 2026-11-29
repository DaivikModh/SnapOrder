import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:flutter/material.dart';

void main() {
  group('Change 2 Localization Tests', () {
    test('English translations exist for Change 2 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('today_menu_owner'), "Today's Menu");
      expect(l10n.translate('awaiting_delivery'), 'Awaiting Delivery');
      expect(l10n.translate('menu_history'), 'Menu History');
      expect(l10n.translate('add_addon'), 'Add Add-on');
      expect(l10n.translate('edit_addon'), 'Edit Add-on');
      expect(l10n.translate('delete_addon'), 'Delete Add-on');
      expect(l10n.translate('visible'), 'Visible');
      expect(l10n.translate('invisible'), 'Invisible');
      expect(l10n.translate('delete_confirm'), isNotEmpty);
      expect(l10n.translate('no_orders_today'), isNotEmpty);
      expect(l10n.translate('no_menu_history'), isNotEmpty);
      expect(l10n.translate('add_thali'), isNotEmpty);
    });

    test('Hindi translations exist for Change 2 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('today_menu_owner'), isNotEmpty);
      expect(l10n.translate('awaiting_delivery'), isNotEmpty);
      expect(l10n.translate('menu_history'), isNotEmpty);
      expect(l10n.translate('add_addon'), isNotEmpty);
      expect(l10n.translate('edit_addon'), isNotEmpty);
      expect(l10n.translate('delete_addon'), isNotEmpty);
      expect(l10n.translate('visible'), isNotEmpty);
      expect(l10n.translate('invisible'), isNotEmpty);
      expect(l10n.translate('add_thali'), isNotEmpty);
    });

    test('Gujarati translations exist for Change 2 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('today_menu_owner'), isNotEmpty);
      expect(l10n.translate('awaiting_delivery'), isNotEmpty);
      expect(l10n.translate('menu_history'), isNotEmpty);
      expect(l10n.translate('add_addon'), isNotEmpty);
      expect(l10n.translate('edit_addon'), isNotEmpty);
      expect(l10n.translate('delete_addon'), isNotEmpty);
      expect(l10n.translate('visible'), isNotEmpty);
      expect(l10n.translate('invisible'), isNotEmpty);
      expect(l10n.translate('add_thali'), isNotEmpty);
    });

    test('today_menu key (customer-facing) is unchanged', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('today_menu'), "Today's Menu");
    });
  });
}
