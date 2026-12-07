import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/auth/forgot_password_screen.dart';
import 'package:frontend/screens/auth/login_screen.dart';
import 'package:frontend/screens/auth/register_customer_screen.dart';
import 'package:frontend/screens/auth/register_owner_screen.dart';
import 'package:frontend/screens/profile/edit_profile_screen.dart';
import 'package:frontend/widgets/missing_email_banner.dart';

class _TestAuthProvider extends AuthProvider {
  Map<String, dynamic>? _mockUser;
  bool _mockShowPrompt;
  bool failForgot;

  _TestAuthProvider({
    Map<String, dynamic>? mockUser,
    bool mockShowPrompt = false,
    this.failForgot = false,
  })  : _mockUser = mockUser,
        _mockShowPrompt = mockShowPrompt;

  @override
  Future<String> forgotPassword(String identifier) async {
    if (failForgot) {
      throw Exception('Failed to request password reset');
    }
    return 'If an account exists, a recovery code has been sent.';
  }

  @override
  Map<String, dynamic>? get user => _mockUser;

  @override
  bool get isAuthenticated => _mockUser != null;

  @override
  bool get hasEmail =>
      (_mockUser?['email']?.toString().trim().isNotEmpty ?? false);

  @override
  Future<bool> shouldShowMissingEmailPrompt() async => _mockShowPrompt;

  @override
  Future<void> dismissMissingEmailPrompt() async {
    _mockShowPrompt = false;
    notifyListeners();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Change 11: Login & Password Manager Autofill', () {
    testWidgets('LoginScreen uses AutofillGroup and shows Forgot Password? link', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: LoginScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(AutofillGroup), findsOneWidget);
      expect(find.text('Forgot Password?'), findsOneWidget);
    });

    testWidgets('ForgotPasswordScreen renders step 1 identifier field and Send Recovery Code button', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: ForgotPasswordScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Reset Your Password'), findsOneWidget);
      expect(find.text('Phone Number or Verified Email'), findsOneWidget);
      expect(find.text('Send Recovery Code'), findsOneWidget);
    });

    testWidgets('ForgotPasswordScreen switches to OTP tab with Resend OTP when send succeeds', (tester) async {
      final auth = _TestAuthProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: ForgotPasswordScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'user@example.com');
      await tester.tap(find.text('Send Recovery Code'));
      await tester.pumpAndSettle();

      expect(find.text('6-Digit Recovery Code (OTP)'), findsOneWidget);
      expect(find.text('Reset Password'), findsOneWidget);
      expect(find.textContaining('Resend OTP'), findsOneWidget);
    });
  });

  group('Change 11: Required Email on Registration', () {
    testWidgets('RegisterCustomerScreen requires valid Email Address and wraps form in AutofillGroup', (tester) async {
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

      expect(find.byType(AutofillGroup), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);

      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();

      expect(find.text('Email address is required'), findsOneWidget);
    });

    testWidgets('RegisterOwnerScreen requires valid Email Address and wraps form in AutofillGroup', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: RegisterOwnerScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(AutofillGroup), findsOneWidget);
      expect(find.text('Owner Email Address'), findsOneWidget);
    });
  });

  group('Change 11: Legacy Missing Email Banner & EditProfile Email Verification', () {
    testWidgets('MissingEmailBanner appears when prompt active and dismisses when Later is tapped', (tester) async {
      final auth = _TestAuthProvider(
        mockUser: {'id': 2, 'name': 'Legacy Owner', 'email': null},
        mockShowPrompt: true,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: Scaffold(body: MissingEmailBanner()),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Add your email address for password recovery'), findsOneWidget);
      expect(find.text('Add Email'), findsOneWidget);
      expect(find.text('Remind Later'), findsOneWidget);

      await tester.tap(find.text('Remind Later'));
      await tester.pumpAndSettle();

      expect(find.text('Add your email address for password recovery'), findsNothing);
    });

    testWidgets('EditProfileScreen shows Email Address field and Verify Email action', (tester) async {
      final auth = _TestAuthProvider(
        mockUser: {
          'id': 3,
          'name': 'Test User',
          'phone': '9876543210',
          'email': 'legacy@example.com',
          'email_verified_at': null,
          'role': 'customer',
        },
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
            ChangeNotifierProvider<OwnerProvider>(create: (_) => OwnerProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: EditProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Verify Email'), findsOneWidget);
    });
  });
}
