import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/localization/app_localizations.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'providers/admin_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/customer_provider.dart';
import 'providers/owner_provider.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/auth/language_selection_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/customer/customer_home_screen.dart';
import 'screens/manager/manager_home_screen.dart';
import 'screens/owner/owner_home_screen.dart';
import 'screens/rider/rider_home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize notifications service
  await NotificationService.instance.initialize();

  // Catch all unhandled Flutter framework errors (widget build exceptions, etc.)
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('═══ FLUTTER ERROR ═══');
    debugPrint(details.exceptionAsString());
    debugPrint(details.stack.toString());
  };

  // Catch all unhandled async / platform errors outside the Flutter framework
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('═══ PLATFORM ERROR ═══');
    debugPrint(error.toString());
    debugPrint(stack.toString());
    return true; // mark handled so the app doesn't crash immediately
  };

  final authProvider = AuthProvider();
  await authProvider.initSession();
  runApp(DreamThaliApp(authProvider: authProvider));
}

class DreamThaliApp extends StatelessWidget {
  final AuthProvider? authProvider;
  const DreamThaliApp({super.key, this.authProvider});

  @override
  Widget build(BuildContext context) {
    final auth = authProvider ?? AuthProvider();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider(create: (_) => CustomerProvider()),
        ChangeNotifierProvider(create: (_) => OwnerProvider()),
        ChangeNotifierProvider(create: (_) => AdminProvider()),
      ],
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          return MaterialApp(
            title: 'Dream Thali',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            locale: auth.locale,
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
            home: _getInitialScreen(auth),
          );
        },
      ),
    );
  }

  Widget _getInitialScreen(AuthProvider auth) {
    if (!auth.hasCompletedLanguageSetup) {
      return const LanguageSelectionScreen();
    }

    if (!auth.isAuthenticated) {
      return const LoginScreen();
    }

    switch (auth.role) {
      case 'owner':
        return const OwnerHomeScreen();
      case 'rider':
        return const RiderHomeScreen();
      case 'manager':
        return const ManagerHomeScreen();
      case 'admin':
        return const AdminHomeScreen();
      case 'customer':
      default:
        return const CustomerHomeScreen();
    }
  }
}
