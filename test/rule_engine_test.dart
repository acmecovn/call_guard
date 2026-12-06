import 'package:call_guard/rule_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizePhoneNumber', () {
    test('bỏ khoảng trắng, dấu chấm, gạch ngang, ngoặc', () {
      expect(normalizePhoneNumber('028 1234 5678'), '02812345678');
      expect(normalizePhoneNumber('028.1234.5678'), '02812345678');
      expect(normalizePhoneNumber('028-1234-5678'), '02812345678');
      expect(normalizePhoneNumber('(028) 1234 5678'), '02812345678');
    });

    test('quy đổi +84, 0084 và 84 về dạng nội địa', () {
      expect(normalizePhoneNumber('+84 28 1234 5678'), '02812345678');
      expect(normalizePhoneNumber('0084 28 1234 5678'), '02812345678');
      expect(normalizePhoneNumber('842812345678'), '02812345678');
      expect(normalizePhoneNumber('+84912345678'), '0912345678');
    });

    test('giữ nguyên số nội địa', () {
      expect(normalizePhoneNumber('0912 345 678'), '0912345678');
      expect(normalizePhoneNumber('02812345678'), '02812345678');
    });

    test('chuỗi rỗng hoặc không có chữ số', () {
      expect(normalizePhoneNumber(''), '');
      expect(normalizePhoneNumber('   '), '');
      expect(normalizePhoneNumber('abc'), '');
    });
  });

  group('evaluateNumber', () {
    const rule = BlockRule();

    test('chặn số 028 đủ 11 chữ số', () {
      final check = evaluateNumber('028 1234 5678', rule);
      expect(check.blocked, isTrue);
      expect(check.reason, CheckReason.blocked);
      expect(check.normalized, '02812345678');
      expect(check.digitCount, 11);
    });

    test('chặn cả định dạng quốc tế +84', () {
      final check = evaluateNumber('+84 28 1234 5678', rule);
      expect(check.blocked, isTrue);
      expect(check.normalized, '02812345678');
    });

    test('không chặn số 028 thiếu chữ số', () {
      final check = evaluateNumber('0281234567', rule);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongLength);
      expect(check.digitCount, 10);
    });

    test('không chặn số di động 10 chữ số', () {
      final check = evaluateNumber('0912 345 678', rule);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongPrefix);
    });

    test('không chặn tiền tố khác dù đủ 11 chữ số', () {
      final check = evaluateNumber('02912345678', rule);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongPrefix);
    });

    test('tôn trọng danh sách ngoại lệ', () {
      final withException = rule.copyWith(allowlist: {'02812345678'});
      final check = evaluateNumber('028 1234 5678', withException);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.allowlisted);
    });

    test('không chặn khi quy tắc bị tắt', () {
      final disabled = rule.copyWith(enabled: false);
      final check = evaluateNumber('02812345678', disabled);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.disabled);
    });

    test('đầu vào rỗng', () {
      final check = evaluateNumber('', rule);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.empty);
    });

    test('tiền tố và độ dài tuỳ chỉnh', () {
      const custom = BlockRule(prefix: '024', digits: 10);
      expect(evaluateNumber('0241234567', custom).blocked, isTrue);
      expect(evaluateNumber('02412345678', custom).blocked, isFalse);
    });
  });
}
