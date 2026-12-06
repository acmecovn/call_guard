/// Quy tắc chặn cuộc gọi: số bắt đầu bằng [prefix] và có đúng [digits] chữ số.
///
/// Logic ở đây được giữ đồng bộ với `SpamRules.kt` bên Android để số hiển thị
/// trên màn hình "Thử số" luôn khớp với số bị chặn thật.
class BlockRule {
  const BlockRule({
    this.enabled = true,
    this.prefix = '028',
    this.digits = 11,
    this.allowlist = const <String>{},
  });

  factory BlockRule.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const BlockRule();
    final rawPrefix = (map['prefix'] as String?)?.trim() ?? '028';
    final rawDigits = (map['digits'] as num?)?.toInt() ?? 11;
    final allow = <String>{};
    final rawAllow = map['allowlist'];
    if (rawAllow is List) {
      for (final item in rawAllow) {
        if (item is String && item.isNotEmpty) allow.add(item);
      }
    }
    return BlockRule(
      enabled: map['enabled'] as bool? ?? true,
      prefix: rawPrefix.isEmpty ? '028' : rawPrefix,
      digits: rawDigits <= 0 ? 11 : rawDigits,
      allowlist: allow,
    );
  }

  final bool enabled;
  final String prefix;
  final int digits;

  /// Các số (đã chuẩn hoá) không bao giờ bị chặn.
  final Set<String> allowlist;

  BlockRule copyWith({
    bool? enabled,
    String? prefix,
    int? digits,
    Set<String>? allowlist,
  }) {
    return BlockRule(
      enabled: enabled ?? this.enabled,
      prefix: prefix ?? this.prefix,
      digits: digits ?? this.digits,
      allowlist: allowlist ?? this.allowlist,
    );
  }

  Map<String, Object?> toMap() {
    final sorted = allowlist.toList()..sort();
    return <String, Object?>{
      'enabled': enabled,
      'prefix': prefix,
      'digits': digits,
      'allowlist': sorted,
    };
  }
}

enum CheckReason { blocked, empty, disabled, allowlisted, wrongPrefix, wrongLength }

class NumberCheck {
  const NumberCheck({
    required this.raw,
    required this.normalized,
    required this.blocked,
    required this.reason,
  });

  final String raw;
  final String normalized;
  final bool blocked;
  final CheckReason reason;

  int get digitCount => normalized.length;

  NumberCheck copyWith({bool? blocked, CheckReason? reason}) {
    return NumberCheck(
      raw: raw,
      normalized: normalized,
      blocked: blocked ?? this.blocked,
      reason: reason ?? this.reason,
    );
  }
}

/// Chuẩn hoá số về dạng nội địa Việt Nam bắt đầu bằng `0`.
///
/// - Bỏ khoảng trắng, dấu chấm, gạch ngang, ngoặc...
/// - `+84...`, `0084...`, `84...` được đổi thành `0...`.
String normalizePhoneNumber(String raw) {
  final trimmed = raw.trim();
  final hasPlus = trimmed.startsWith('+');
  var digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  if (hasPlus && digits.startsWith('84')) {
    digits = '0${digits.substring(2)}';
  } else if (digits.startsWith('0084')) {
    digits = '0${digits.substring(4)}';
  } else if (digits.startsWith('84') && digits.length >= 11) {
    digits = '0${digits.substring(2)}';
  }
  return digits;
}

NumberCheck evaluateNumber(String raw, BlockRule rule) {
  final normalized = normalizePhoneNumber(raw);
  final base = NumberCheck(
    raw: raw,
    normalized: normalized,
    blocked: false,
    reason: CheckReason.empty,
  );
  if (normalized.isEmpty) return base;
  if (!rule.enabled) return base.copyWith(reason: CheckReason.disabled);
  if (rule.allowlist.contains(normalized)) {
    return base.copyWith(reason: CheckReason.allowlisted);
  }
  if (!normalized.startsWith(rule.prefix)) {
    return base.copyWith(reason: CheckReason.wrongPrefix);
  }
  if (normalized.length != rule.digits) {
    return base.copyWith(reason: CheckReason.wrongLength);
  }
  return base.copyWith(blocked: true, reason: CheckReason.blocked);
}
