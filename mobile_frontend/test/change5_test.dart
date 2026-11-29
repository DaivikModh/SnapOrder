import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/screens/auth/register_customer_screen.dart';
import 'package:frontend/widgets/profile_avatar_picker.dart';

void main() {
  group('Change 5 Localization Tests', () {
    test('English translations exist for Change 5 keys', () {
      final l10n = AppLocalizations(const Locale('en'));
      expect(l10n.translate('profile_photo_optional'), 'Profile Photo (Optional)');
      expect(l10n.translate('choose_photo'), 'Choose Photo');
      expect(l10n.translate('remove_photo'), 'Remove Photo');
      expect(l10n.translate('included_components'), 'Included Components:');
      expect(l10n.translate('add_thali_to_cart'), 'Add Thali to Cart');
      expect(l10n.translate('thali_added'), 'Thali added to cart!');
    });

    test('Hindi translations exist for Change 5 keys', () {
      final l10n = AppLocalizations(const Locale('hi'));
      expect(l10n.translate('profile_photo_optional'), 'प्रोफ़ाइल फ़ोटो (वैकल्पिक)');
      expect(l10n.translate('choose_photo'), 'फ़ोटो चुनें');
      expect(l10n.translate('remove_photo'), 'फ़ोटो हटाएं');
      expect(l10n.translate('included_components'), 'शामिल सामग्री:');
      expect(l10n.translate('add_thali_to_cart'), 'थाली कार्ट में जोड़ें');
      expect(l10n.translate('thali_added'), 'थाली कार्ट में जुड़ गई!');
    });

    test('Gujarati translations exist for Change 5 keys', () {
      final l10n = AppLocalizations(const Locale('gu'));
      expect(l10n.translate('profile_photo_optional'), 'પ્રોફાઇલ ફોટો (વૈકલ્પિક)');
      expect(l10n.translate('choose_photo'), 'ફોટો પસંદ કરો');
      expect(l10n.translate('remove_photo'), 'ફોટો કાઢો');
      expect(l10n.translate('included_components'), 'સમાવિષ્ટ વસ્તુઓ:');
      expect(l10n.translate('add_thali_to_cart'), 'થાળી કાર્ટમાં ઉમેરો');
      expect(l10n.translate('thali_added'), 'થાળી કાર્ટમાં ઉમેરાઈ ગઈ!');
    });
  });

  group('Change 5 Standard Inputs Theming Test', () {
    test('AppTheme enforces FloatingLabelBehavior.always for static, non-animated inputs', () {
      final theme = AppTheme.lightTheme;
      expect(theme.inputDecorationTheme.floatingLabelBehavior, FloatingLabelBehavior.always);
      expect(theme.inputDecorationTheme.border, isNotNull);
      expect(theme.inputDecorationTheme.enabledBorder, isNotNull);
      expect(theme.inputDecorationTheme.focusedBorder, isNotNull);
    });

    testWidgets('Populated form field renders with static label and content without collision', (WidgetTester tester) async {
      final controller = TextEditingController(text: 'John Doe');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16.0),
              child: TextFormField(
                controller: controller,
                decoration: const InputDecoration(labelText: 'Full Name'),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('John Doe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Change 5 ProfileAvatarPicker Widget Test', () {
    testWidgets('ProfileAvatarPicker renders optional badge and handles selection and clearing', (WidgetTester tester) async {
      Uint8List? selectedBytes;
      bool cleared = false;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return ProfileAvatarPicker(
                  imageBytes: selectedBytes,
                  onImageSelected: (bytes) {
                    setState(() => selectedBytes = bytes);
                  },
                  onClear: () {
                    setState(() {
                      selectedBytes = null;
                      cleared = true;
                    });
                  },
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify optional label is visible
      expect(find.text('Profile Photo (Optional)'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsOneWidget);

      // Tap camera icon to open options
      await tester.tap(find.byType(PositionTile));
      await tester.pumpAndSettle();

      expect(find.text('Choose Photo'), findsOneWidget);
      expect(find.text('Chef'), findsOneWidget);

      // Select preset
      await tester.tap(find.text('Chef'));
      await tester.pumpAndSettle();

      expect(selectedBytes, isNotNull);
      expect(find.text('Remove Photo'), findsOneWidget);

      // Clear photo
      await tester.tap(find.text('Remove Photo'));
      await tester.pumpAndSettle();

      expect(selectedBytes, isNull);
      expect(cleared, isTrue);
    });

    testWidgets('RegisterCustomerScreen includes ProfileAvatarPicker and optional label', (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: RegisterCustomerScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(ProfileAvatarPicker), findsOneWidget);
      expect(find.text('Profile Photo (Optional)'), findsOneWidget);
    });
  });
}
