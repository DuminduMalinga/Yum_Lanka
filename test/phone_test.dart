import 'package:flutter_test/flutter_test.dart';
import 'package:yum_lanka/core/utils/phone.dart';

void main() {
  test('accepts a Sri Lankan number however it is typed', () {
    for (final typed in ['0771234567', '077 123 4567', '077-123-4567', '+94771234567', '+94 77 123 4567', '94771234567', '0094771234567', '+94 (0) 77 123 4567', '0112 345 678']) {
      expect(isSriLankanPhone(typed), isTrue, reason: typed);
    }
  });

  test('refuses everything else', () {
    for (final typed in ['', '12', '077123456', '07712345678', '+1 415 555 2671', '+94 07 1234567', 'abc', '077 123 4567 ext 2', '0' * 30]) {
      expect(isSriLankanPhone(typed), isFalse, reason: typed);
    }
  });
}
