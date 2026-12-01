import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:frontend/core/localization/app_localizations.dart';
import 'package:frontend/core/services/api_service.dart';
import 'package:frontend/core/widgets/initials_avatar.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/owner_provider.dart';
import 'package:frontend/screens/auth/register_owner_screen.dart';
import 'package:frontend/screens/profile/edit_profile_screen.dart';

void main() {
  group('Change 10: Image Magic-Byte & Size Validation', () {
    test('Detects JPEG, PNG, and WebP magic bytes accurately', () {
      final pngBytes = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00];
      final jpgBytes = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10];
      final webpBytes = [
        0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
      ];

      expect(ApiService.detectImageMimeType(pngBytes), equals('image/png'));
      expect(ApiService.detectImageMimeType(jpgBytes), equals('image/jpeg'));
      expect(ApiService.detectImageMimeType(webpBytes), equals('image/webp'));
      expect(ApiService.validateImageBytes(pngBytes), isNull);
      expect(ApiService.validateImageBytes(jpgBytes), isNull);
      expect(ApiService.validateImageBytes(webpBytes), isNull);
    });

    test('Rejects empty, invalid/non-image, and oversized (>5MB) buffers', () {
      expect(ApiService.validateImageBytes([]), isNotNull);
      expect(
        ApiService.validateImageBytes('Not an image'.codeUnits),
        contains('Unsupported image format'),
      );

      final oversized = Uint8List(ApiService.maxImageBytes + 1);
      oversized[0] = 0x89;
      oversized[1] = 0x50;
      oversized[2] = 0x4E;
      oversized[3] = 0x47;
      oversized[4] = 0x0D;
      oversized[5] = 0x0A;
      oversized[6] = 0x1A;
      oversized[7] = 0x0A;
      expect(ApiService.validateImageBytes(oversized), contains('too large'));
    });
  });

  group('Change 10: Restaurant Registration Photo Field', () {
    testWidgets('RegisterOwnerScreen shows Restaurant Photo (Optional) picker alongside owner avatar', (tester) async {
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

      expect(find.text('Profile Photo (Optional)'), findsOneWidget);
      expect(find.text('Restaurant Photo (Optional)'), findsOneWidget);
      expect(find.text('Choose Photo'), findsOneWidget);
      expect(find.text('Submit for Review'), findsOneWidget);
    });
  });

  group('Change 10: EditProfileScreen & InitialsAvatar', () {
    testWidgets('EditProfileScreen renders user avatar and Save Changes control', (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
            ChangeNotifierProvider<OwnerProvider>(create: (_) => OwnerProvider()),
          ],
          child: const MaterialApp(
            localizationsDelegates: [AppLocalizations.delegate],
            home: EditProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.byType(InitialsAvatar), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);
    });
  });
}
