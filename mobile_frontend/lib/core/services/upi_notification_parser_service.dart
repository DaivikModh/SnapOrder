import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../providers/owner_provider.dart';

class ParsedUpiNotification {
  final double amount;
  final String? transactionRef;
  final String? senderName;
  final String rawText;

  ParsedUpiNotification({
    required this.amount,
    this.transactionRef,
    this.senderName,
    required this.rawText,
  });

  @override
  String toString() {
    return 'ParsedUpiNotification(amount: ₹$amount, ref: $transactionRef, sender: $senderName)';
  }
}

class UpiNotificationParserService {
  UpiNotificationParserService._();
  static final UpiNotificationParserService instance = UpiNotificationParserService._();

  static const MethodChannel _channel = MethodChannel('com.example.frontend/upi_notification');

  OwnerProvider? _ownerProvider;
  bool _isInitialized = false;

  /// Initialize listener with OwnerProvider reference
  void initialize(OwnerProvider ownerProvider) {
    _ownerProvider = ownerProvider;
    if (_isInitialized) return;
    _isInitialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onNotificationReceived') {
        final Map<dynamic, dynamic>? args = call.arguments as Map<dynamic, dynamic>?;
        if (args != null) {
          final String title = args['title']?.toString() ?? '';
          final String text = args['text']?.toString() ?? '';
          final String bigText = args['bigText']?.toString() ?? '';
          final String fullText = '$title $text $bigText'.trim();
          await handleIncomingNotificationText(fullText);
        }
      }
    });
  }

  /// Check whether Android Notification Access permission is granted
  Future<bool> isNotificationAccessGranted() async {
    try {
      final bool? granted = await _channel.invokeMethod<bool>('isNotificationAccessGranted');
      return granted ?? false;
    } catch (e) {
      debugPrint('Error checking notification access: $e');
      return false;
    }
  }

  /// Open Android Notification Access Settings
  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (e) {
      debugPrint('Error opening notification settings: $e');
    }
  }

  /// Parse text from SMS or UPI app push notification
  static ParsedUpiNotification? parse(String rawText) {
    if (rawText.trim().isEmpty) return null;

    final lower = rawText.toLowerCase();

    // 1. Must NOT be an outgoing/debit notification
    final debitKeywords = [
      'debited',
      'sent to',
      'paid to',
      'transferred to',
      'payment of', // Often "Payment of Rs X to merchant was successful"
      'spent',
      'withdrawn',
    ];
    // If it clearly indicates a debit and does NOT have credit keywords
    bool hasDebit = debitKeywords.any((kw) => lower.contains(kw));
    bool hasCredit = lower.contains('credited') ||
        lower.contains('received') ||
        lower.contains('credit') ||
        lower.contains('deposited') ||
        lower.contains('has sent you') ||
        lower.contains('payment received');

    if (hasDebit && !hasCredit) {
      return null;
    }

    // Must have at least some credit indicator
    if (!hasCredit) {
      return null;
    }

    // 2. Extract Amount
    // Matches ₹ 120, Rs. 120.50, INR 500, or numbers followed by Rs/INR
    final amountRegex = RegExp(
      r'(?:(?:rs\.?|inr|₹)\s*([\d,]+(?:\.\d{1,2})?))|(?:([\d,]+(?:\.\d{1,2})?)\s*(?:rs\.?|inr|₹))',
      caseSensitive: false,
    );

    final amountMatch = amountRegex.firstMatch(rawText);
    if (amountMatch == null) return null;

    String? amountStr = amountMatch.group(1) ?? amountMatch.group(2);
    if (amountStr == null) return null;
    amountStr = amountStr.replaceAll(',', '');

    final double? parsedAmount = double.tryParse(amountStr);
    if (parsedAmount == null || parsedAmount <= 0) return null;

    // 3. Extract UTR / Transaction Reference (typically 12 digits or alphanumeric ref)
    String? transactionRef;
    final refRegex = RegExp(
      r'(?:ref(?:\s*no)?|utr|txn(?:\s*id)?|rrn)[\s.:/=-]*([A-Za-z0-9]{8,22})',
      caseSensitive: false,
    );
    final refMatch = refRegex.firstMatch(rawText);
    if (refMatch != null) {
      transactionRef = refMatch.group(1);
    } else {
      // Fallback: search for 12-digit numeric UTR commonly used in Indian UPI
      final utrRegex = RegExp(r'\b(\d{12})\b');
      final utrMatch = utrRegex.firstMatch(rawText);
      if (utrMatch != null) {
        transactionRef = utrMatch.group(1);
      }
    }

    // 4. Extract Sender Name
    String? senderName;
    final senderRegex = RegExp(
      r'(?:from|by)\s+([A-Za-z\s]{3,30}?)(?:\s*(?:\.|\(|$|\bon\b|\bvia\b|\bref\b|\bupi\b|\busing\b|\ba\/c\b))',
      caseSensitive: false,
    );
    final senderMatch = senderRegex.firstMatch(rawText);
    if (senderMatch != null) {
      final name = senderMatch.group(1)?.trim();
      if (name != null && name.length >= 2 && !name.toLowerCase().contains('upi')) {
        senderName = name;
      }
    }

    return ParsedUpiNotification(
      amount: parsedAmount,
      transactionRef: transactionRef,
      senderName: senderName,
      rawText: rawText,
    );
  }

  /// Process incoming notification text and send event to backend if matched
  Future<Map<String, dynamic>> handleIncomingNotificationText(String rawText) async {
    final parsed = parse(rawText);
    if (parsed == null) {
      return {
        'success': false,
        'message': 'No credit payment pattern detected in notification text',
      };
    }

    if (_ownerProvider == null) {
      return {
        'success': false,
        'message': 'OwnerProvider not initialized',
      };
    }

    // Check if auto-verification is enabled for this restaurant
    if (!_ownerProvider!.isAutoUpiVerificationEnabled) {
      return {
        'success': false,
        'message': 'Auto UPI verification is disabled in restaurant settings',
      };
    }

    try {
      final result = await _ownerProvider!.sendUpiNotificationEvent(
        amount: parsed.amount,
        transactionRef: parsed.transactionRef,
        senderName: parsed.senderName,
        rawText: parsed.rawText,
      );
      return result;
    } catch (e) {
      debugPrint('Error sending UPI notification event: $e');
      return {
        'success': false,
        'message': e.toString(),
      };
    }
  }
}
