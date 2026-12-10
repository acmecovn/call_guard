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

  group('evaluateNumber (đa quy tắc)', () {
    final r028 = BlockRule(id: '1', label: '028 TP.HCM', prefix: '028', digits: 11);
    final r027 = BlockRule(id: '2', label: '027...', prefix: '027', digits: 11, enabled: false);

    test('chặn số 028 đủ 11 chữ số theo quy tắc bật', () {
      final check = evaluateNumber('028 1234 5678', [r028, r027]);
      expect(check.blocked, isTrue);
      expect(check.reason, CheckReason.blocked);
      expect(check.matchedRule?.id, '1');
      expect(check.normalized, '02812345678');
      expect(check.digitCount, 11);
    });

    test('chặn cả định dạng quốc tế +84', () {
      final check = evaluateNumber('+84 28 1234 5678', [r028]);
      expect(check.blocked, isTrue);
      expect(check.normalized, '02812345678');
    });

    test('quy tắc tắt không bị áp dụng', () {
      final check = evaluateNumber('02712345678', [r027]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.disabled);
    });

    test('không chặn số di động 10 chữ số', () {
      final check = evaluateNumber('0912 345 678', [r028]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongPrefix);
    });

    test('không chặn tiền tố khác dù đủ 11 chữ số', () {
      final check = evaluateNumber('02912345678', [r028]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongPrefix);
    });

    test('không chặn 028 thiếu chữ số (wrong length)', () {
      final check = evaluateNumber('0281234567', [r028]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongLength);
      expect(check.digitCount, 10);
    });

    test('quy tắc sau có độ dài khác thì vẫn được kiểm tra', () {
      final rShort = BlockRule(id: '3', label: '028 ngắn', prefix: '028', digits: 8);
      final check = evaluateNumber('02812345', [r028, rShort]);
      expect(check.blocked, isTrue);
      expect(check.matchedRule?.id, '3');
    });

    test('tôn trọng danh sách ngoại lệ của quy tắc', () {
      final withException = r028.copyWith(allowlist: {'02812345678'});
      final check = evaluateNumber('028 1234 5678', [withException]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.allowlisted);
    });

    test('đầu số whitelist 02873 được miễn chặn dù đủ 11 số', () {
      final withWhitelist =
          r028.copyWith(prefixAllowlist: {'02873', '028228'});
      final check = evaluateNumber('02873123456', [withWhitelist]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.whitelistedPrefix);
      expect(check.whitelistPrefix, '02873');
      expect(check.matchedRule?.id, '1');
    });

    test('đầu số whitelist 028228 được miễn chặn (cả dạng +84)', () {
      final withWhitelist =
          r028.copyWith(prefixAllowlist: {'02873', '028228'});
      final check = evaluateNumber('+84 28 2281 2345', [withWhitelist]);
      expect(check.normalized, '02822812345');
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.whitelistedPrefix);
      expect(check.whitelistPrefix, '028228');
    });

    test('số 028 ngoài vùng whitelist vẫn bị chặn', () {
      final withWhitelist =
          r028.copyWith(prefixAllowlist: {'02873', '028228'});
      final check = evaluateNumber('02874123456', [withWhitelist]);
      expect(check.blocked, isTrue);
      expect(check.reason, CheckReason.blocked);
      expect(check.whitelistPrefix, isNull);
    });

    test('whitelist chỉ áp dụng khi đủ độ dài của quy tắc', () {
      final withWhitelist = r028.copyWith(prefixAllowlist: {'02873'});
      final check = evaluateNumber('0287312345', [withWhitelist]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.wrongLength);
    });

    test('whitelist thắng quy tắc chặn trùng tiền tố đứng trước', () {
      final blockingFirst = BlockRule(
        id: '9',
        label: '028 chặn hết',
        prefix: '028',
        digits: 11,
      );
      final withWhitelist =
          r028.copyWith(prefixAllowlist: {'02873'});
      final check =
          evaluateNumber('02873123456', [blockingFirst, withWhitelist]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.whitelistedPrefix);
    });

    test('prefixAllowlist round-trip qua toMap/fromMap, thiếu trường = rỗng',
        () {
      final rule = r028.copyWith(prefixAllowlist: {'02873', '028228'});
      final restored = BlockRule.fromMap(rule.toMap());
      expect(restored.prefixAllowlist, {'02873', '028228'});

      final legacy = <String, Object?>{
        'id': '1',
        'label': '028',
        'enabled': true,
        'prefix': '028',
        'digits': 11,
        'allowlist': <String>[],
      };
      expect(BlockRule.fromMap(legacy).prefixAllowlist, isEmpty);
    });

    test('không chặn khi tất cả quy tắc bị tắt', () {
      final allOff = r028.copyWith(enabled: false);
      final check = evaluateNumber('02812345678', [allOff]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.disabled);
    });

    test('danh sách rỗng', () {
      final check = evaluateNumber('02812345678', <BlockRule>[]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.disabled);
    });

    test('đầu vào rỗng', () {
      final check = evaluateNumber('', [r028]);
      expect(check.blocked, isFalse);
      expect(check.reason, CheckReason.empty);
    });
  });

  group('RuleSet', () {
    test('fromList sắp xếp quy tắc bật lên trước', () {
      final set = RuleSet.fromList([
        <String, Object?>{'id': 'a', 'label': 'Tắt', 'enabled': false, 'prefix': '027', 'digits': 11},
        <String, Object?>{'id': 'b', 'label': 'Bật', 'enabled': true, 'prefix': '028', 'digits': 11},
      ]);
      expect(set.rules.first.id, 'b');
    });
  });
}
