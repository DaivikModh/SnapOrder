import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

class ExternalLaunchService {
  static final ExternalLaunchService _instance = ExternalLaunchService._internal();
  static ExternalLaunchService get instance => _instance;
  ExternalLaunchService._internal();

  /// Launches the phone dialer with the contextual phone number prefilled.
  /// Never makes direct calls; only opens the device dialer.
  static Future<bool> launchDialer(String? phoneNumber) async {
    if (phoneNumber == null || phoneNumber.trim().isEmpty) {
      return false;
    }

    final trimmed = phoneNumber.trim();
    // Normalize: preserve leading +, strip other non-digit characters
    final hasPlus = trimmed.startsWith('+');
    final digitsOnly = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    final normalized = hasPlus ? '+$digitsOnly' : digitsOnly;

    if (normalized.isEmpty || (hasPlus && normalized.length == 1)) {
      return false;
    }

    try {
      final uri = Uri(scheme: 'tel', path: normalized);
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return false;
    } catch (e) {
      debugPrint('Error launching dialer: $e');
      return false;
    }
  }

  /// Launches Google Maps (or platform map handler) for a delivery destination.
  /// Prioritizes valid coordinates; falls back to address query when coordinates are null/zero.
  static Future<bool> launchMaps({
    double? latitude,
    double? longitude,
    String? addressText,
  }) async {
    final hasValidCoords = latitude != null &&
        longitude != null &&
        (latitude != 0.0 || longitude != 0.0) &&
        !latitude.isNaN &&
        !longitude.isNaN;

    final cleanAddress = addressText?.trim() ?? '';

    if (!hasValidCoords && cleanAddress.isEmpty) {
      return false;
    }

    try {
      if (hasValidCoords) {
        // First attempt native geo intent on Android
        final geoUri = Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude');
        if (await canLaunchUrl(geoUri)) {
          final launched = await launchUrl(geoUri, mode: LaunchMode.externalApplication);
          if (launched) return true;
        }

        // Web / Google Maps URL fallback
        final webMapsUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
        );
        if (await canLaunchUrl(webMapsUri)) {
          return await launchUrl(webMapsUri, mode: LaunchMode.externalApplication);
        }
      } else {
        // Address text query
        final webMapsUri = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(cleanAddress)}',
        );
        if (await canLaunchUrl(webMapsUri)) {
          return await launchUrl(webMapsUri, mode: LaunchMode.externalApplication);
        }
      }
      return false;
    } catch (e) {
      debugPrint('Error launching Maps: $e');
      return false;
    }
  }

  /// Launches an installed UPI app with the restaurant payee and exact order amount prefilled.
  static Future<bool> launchUpi({
    String? upiUri,
    String? upiId,
    String? payeeName,
    double? amount,
    String? orderNote,
  }) async {
    try {
      Uri? uri;
      if (upiUri != null && upiUri.trim().isNotEmpty) {
        uri = Uri.tryParse(upiUri.trim());
      }
      if (uri == null) {
        final cleanUpi = upiId?.trim() ?? '';
        if (cleanUpi.isEmpty || !cleanUpi.contains('@')) {
          return false;
        }
        if (amount == null || amount <= 0 || amount.isNaN) {
          return false;
        }

        final cleanPayee = (payeeName != null && payeeName.trim().isNotEmpty)
            ? payeeName.trim()
            : 'Dream Thali Restaurant';
        final cleanNote = orderNote?.trim() ?? 'Dream Thali Payment';
        final formattedAmount = amount.toStringAsFixed(2);

        final upiUrlString =
            'upi://pay?pa=$cleanUpi&pn=${Uri.encodeComponent(cleanPayee)}&am=$formattedAmount&cu=INR&tn=${Uri.encodeComponent(cleanNote)}';
        uri = Uri.tryParse(upiUrlString);
      }

      if (uri != null) {
        // 1. Try launching directly with LaunchMode.externalNonBrowserApplication (standard for native Android intent apps)
        try {
          final launched = await launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication);
          if (launched) return true;
        } catch (e) {
          debugPrint('launchUrl externalNonBrowserApplication failed: $e');
        }

        // 2. Try launching with LaunchMode.externalApplication
        try {
          final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (launched) return true;
        } catch (e) {
          debugPrint('launchUrl externalApplication failed: $e');
        }

        // 3. Fallback check with canLaunchUrl
        try {
          if (await canLaunchUrl(uri)) {
            return await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        } catch (e) {
          debugPrint('canLaunchUrl check failed: $e');
        }
      }
      return false;
    } catch (e) {
      debugPrint('Error launching UPI: $e');
      return false;
    }
  }
}
