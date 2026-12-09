/// Một quy tắc chặn duy nhất (ví dụ: "028, đủ 11 chữ số").
class BlockRule {
  const BlockRule({
    required this.id,
    required this.label,
    this.enabled = true,
    required this.prefix,
    required this.digits,
    this.allowlist = const <String>{},
  });

  factory BlockRule.fromMap(Map<Object?, Object?> map) {
    final rawAllow = <String>{};
    final rawList = map['allowlist'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is String && item.isNotEmpty) rawAllow.add(item);
      }
    }
    return BlockRule(
      id: (map['id'] as String?)?.isNotEmpty == true
          ? map['id'] as String
          : DateTime.now().millisecondsSinceEpoch.toString(),
      label: (map['label'] as String?)?.isNotEmpty == true
          ? map['label'] as String
          : (map['prefix'] as String?) ?? '',
      enabled: map['enabled'] as bool? ?? true,
      prefix: (map['prefix'] as String?)?.trim().isNotEmpty == true
          ? (map['prefix'] as String).trim()
          : '028',
      digits: ((map['digits'] as num?)?.toInt() ?? 11).clamp(2, 15),
      allowlist: rawAllow,
    );
  }

  /// Mã duy nhất của quy tắc (dùng để xóa/sửa chính xác).
  final String id;

  /// Tên hiển thị (ví dụ: "028 TP.HCM", "027...").
  final String label;

  final bool enabled;
  final String prefix;
  final int digits;

  /// Các số (đã chuẩn hoá) không bao giờ bị chặn bởi quy tắc này.
  final Set<String> allowlist;

  String get summary => '$prefix · $digits chữ số';

  BlockRule copyWith({
    String? id,
    String? label,
    bool? enabled,
    String? prefix,
    int? digits,
    Set<String>? allowlist,
  }) {
    return BlockRule(
      id: id ?? this.id,
      label: label ?? this.label,
      enabled: enabled ?? this.enabled,
      prefix: prefix ?? this.prefix,
      digits: digits ?? this.digits,
      allowlist: allowlist ?? this.allowlist,
    );
  }

  Map<String, Object?> toMap() {
    final sorted = allowlist.toList()..sort();
    return <String, Object?>{
      'id': id,
      'label': label,
      'enabled': enabled,
      'prefix': prefix,
      'digits': digits,
      'allowlist': sorted,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BlockRule &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          label == other.label &&
          enabled == other.enabled &&
          prefix == other.prefix &&
          digits == other.digits &&
          allowlist == other.allowlist;

  @override
  int get hashCode =>
      Object.hash(id, label, enabled, prefix, digits, allowlist);
}

/// Tập hợp các quy tắc, dùng để đánh giá một số điện thoại.
class RuleSet {
  const RuleSet(this.rules);

  /// Quy tắc đã sắp xếp theo thứ tự ưu tiên (index thấp kiểm tra trước).
  final List<BlockRule> rules;

  factory RuleSet.fromList(List<Map<Object?, Object?>> maps) {
    return RuleSet(
      maps.map((m) => BlockRule.fromMap(m)).toList()
        ..sort((a, b) {
          // Quy tắc bật lên trước, rồi theo thứ tự đã có.
          if (a.enabled == b.enabled) return 0;
          return a.enabled ? -1 : 1;
        }),
    );
  }

  List<Map<String, Object?>> toMaps() => rules.map((r) => r.toMap()).toList();

  /// Tìm quy tắc đầu tiên khớp số (trong các quy tắc đang bật).
  BlockRule? findMatching(String normalized) {
    for (final rule in rules.where((r) => r.enabled)) {
      if (normalized.startsWith(rule.prefix)) {
        return rule;
      }
    }
    return null;
  }
}

enum CheckReason {
  blocked,
  empty,
  disabled,
  allowlisted,
  wrongPrefix,
  wrongLength,
  noRules,
}

class NumberCheck {
  const NumberCheck({
    required this.raw,
    required this.normalized,
    required this.blocked,
    required this.reason,
    this.matchedRule,
  });

  final String raw;
  final String normalized;
  final bool blocked;

  /// Lý do chặn / không chặn.
  final CheckReason reason;

  /// Quy tắc đã khớp (null nếu không chặn).
  final BlockRule? matchedRule;

  int get digitCount => normalized.length;

  NumberCheck copyWith({
    bool? blocked,
    CheckReason? reason,
    BlockRule? matchedRule,
  }) {
    return NumberCheck(
      raw: raw,
      normalized: normalized,
      blocked: blocked ?? this.blocked,
      reason: reason ?? this.reason,
      matchedRule: matchedRule ?? this.matchedRule,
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

/// Đánh giá một số nguyên thô với danh sách quy tắc.
NumberCheck evaluateNumber(String raw, List<BlockRule> rules) {
  final normalized = normalizePhoneNumber(raw);
  final base = NumberCheck(
    raw: raw,
    normalized: normalized,
    blocked: false,
    reason: CheckReason.empty,
  );
  if (normalized.isEmpty) return base;

  final enabledRules = rules.where((r) => r.enabled).toList();
  if (enabledRules.isEmpty) {
    return base.copyWith(reason: CheckReason.disabled);
  }

  // Các quy tắc bật có tiền tố khớp đầu số.
  final prefixMatches = <BlockRule>[];
  for (final rule in enabledRules) {
    if (normalized.startsWith(rule.prefix)) {
      prefixMatches.add(rule);
    }
  }

  if (prefixMatches.isEmpty) {
    return base.copyWith(reason: CheckReason.wrongPrefix);
  }

  // Trung ưu tiên: quy tắc có đủ độ dài và không nằm ngoại lệ.
  for (final rule in prefixMatches) {
    if (normalized.length != rule.digits) continue;
    if (rule.allowlist.contains(normalized)) {
      return base.copyWith(reason: CheckReason.allowlisted);
    }
    return base.copyWith(blocked: true, reason: CheckReason.blocked, matchedRule: rule);
  }

  // Có quy tắc khớp tiền tố nhưng sai độ dài.
  return base.copyWith(reason: CheckReason.wrongLength);
}
