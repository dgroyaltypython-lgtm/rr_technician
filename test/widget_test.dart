import 'package:flutter_test/flutter_test.dart';
import 'package:rrdf_technician/api.dart';

void main() {
  group('Technician QR token parsing', () {
    test('extracts a ticket token from the CRM technician URL', () {
      const token = '0123456789abcdef0123456789abcdef';
      final parsed = tokenFromQr('https://crm.example.com/field/$token');
      expect(parsed, token);
    });

    test('accepts a raw ticket token', () {
      const token = '0123456789abcdef0123456789abcdef';
      expect(tokenFromQr(token), token);
    });

    test('rejects empty and malformed QR content', () {
      expect(tokenFromQr(''), isNull);
      expect(tokenFromQr('not-a-valid-ticket'), isNull);
    });
  });
}
