import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/services/upi_notification_parser_service.dart';

void main() {
  group('UpiNotificationParserService Unit Tests', () {
    test('Correctly parses Google Pay incoming notification', () {
      const text = 'Received ₹120.00 from Rahul Sharma (SBI - 1234). UPI Ref: 432198765432';
      final parsed = UpiNotificationParserService.parse(text);

      expect(parsed, isNotNull);
      expect(parsed!.amount, 120.0);
      expect(parsed.transactionRef, '432198765432');
      expect(parsed.senderName?.toLowerCase().contains('rahul'), isTrue);
    });

    test('Correctly parses PhonePe notification', () {
      const text = 'Payment of ₹150 received from Amit Patel. Txn ID: 498765432109';
      final parsed = UpiNotificationParserService.parse(text);

      expect(parsed, isNotNull);
      expect(parsed!.amount, 150.0);
      expect(parsed.transactionRef, '498765432109');
    });

    test('Correctly parses Bank SMS notification with Rs and UTR', () {
      const text = 'Dear Customer, your A/c ending 4567 credited by Rs 250.50 on 29-Nov-26 by UPI ref 412389123456';
      final parsed = UpiNotificationParserService.parse(text);

      expect(parsed, isNotNull);
      expect(parsed!.amount, 250.50);
      expect(parsed.transactionRef, '412389123456');
    });

    test('Correctly parses notification with comma in amount', () {
      const text = 'You have received INR 1,250.00 from Priya Shah UPI Ref 432109876543';
      final parsed = UpiNotificationParserService.parse(text);

      expect(parsed, isNotNull);
      expect(parsed!.amount, 1250.0);
      expect(parsed.transactionRef, '432109876543');
    });

    test('Rejects debit / outgoing payment notifications', () {
      const debitText1 = 'A/c *1234 debited by Rs 150.00 on 29-Nov-26 to merchant transfer.';
      final parsed1 = UpiNotificationParserService.parse(debitText1);
      expect(parsed1, isNull);

      const debitText2 = 'Sent ₹200 to Ramesh Kumar successfully.';
      final parsed2 = UpiNotificationParserService.parse(debitText2);
      expect(parsed2, isNull);

      const debitText3 = 'Paid Rs 80 at Starbucks using UPI.';
      final parsed3 = UpiNotificationParserService.parse(debitText3);
      expect(parsed3, isNull);
    });

    test('Rejects non-financial notifications', () {
      const nonFinancial = 'Your order is ready for pickup!';
      final parsed = UpiNotificationParserService.parse(nonFinancial);
      expect(parsed, isNull);
    });
  });
}
