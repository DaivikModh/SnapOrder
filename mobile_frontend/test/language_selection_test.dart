import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/services/location_service.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/screens/auth/language_selection_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LanguageSelectionScreen Widget Tests', () {
    testWidgets('renders language options and continue button', (WidgetTester tester) async {
      final auth = AuthProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: [
              Locale('en', ''),
              Locale('hi', ''),
              Locale('gu', ''),
            ],
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: LanguageSelectionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Dream Thali'), findsOneWidget);
      expect(find.text('English'), findsWidgets);
      expect(find.text('हिन्दी'), findsOneWidget);
      expect(find.text('ગુજરાતી'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Allow Location Access'), findsOneWidget);
    });

    testWidgets('switching language updates selection and triggers auth setLanguage', (WidgetTester tester) async {
      final auth = AuthProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: Consumer<AuthProvider>(
            builder: (context, authProvider, _) {
              return MaterialApp(
                locale: authProvider.locale,
                supportedLocales: const [
                  Locale('en', ''),
                  Locale('hi', ''),
                  Locale('gu', ''),
                ],
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: const LanguageSelectionScreen(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Hindi
      await tester.tap(find.text('हिन्दी'));
      await tester.pumpAndSettle();

      expect(auth.locale.languageCode, 'hi');
      expect(find.text('स्नैपऑर्डर में आपका स्वागत है'), findsOneWidget);
      expect(find.text('आगे बढ़ें'), findsOneWidget);

      // Tap Gujarati
      await tester.tap(find.text('ગુજરાતી'));
      await tester.pumpAndSettle();

      expect(auth.locale.languageCode, 'gu');
      expect(find.text('સ્નેપઓર્ડરમાં આપનું સ્વાગત છે'), findsOneWidget);
      expect(find.text('આગળ વધો'), findsOneWidget);
    });

    testWidgets('tapping continue completes setup and requests location', (WidgetTester tester) async {
      final auth = AuthProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [
              Locale('en', ''),
              Locale('hi', ''),
              Locale('gu', ''),
            ],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => const LanguageSelectionScreen(isModal: true),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open the screen
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Continue'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(auth.hasCompletedLanguageSetup, isTrue);
      expect(LocationService.instance.currentState, isNot(LocationPermissionState.notDetermined));
    });
  });
}
