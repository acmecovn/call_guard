package com.example.call_guard

/**
 * Chuẩn hoá & đánh giá số. Giữ đồng bộ với `normalizePhoneNumber()` trong
 * `lib/rule_engine.dart`.
 */
object SpamRules {
    fun normalize(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        val trimmed = raw.trim()
        val hasPlus = trimmed.startsWith("+")
        var digits = trimmed.filter { it in '0'..'9' }
        if (digits.isEmpty()) return ""
        digits = when {
            hasPlus && digits.startsWith("84") -> "0" + digits.substring(2)
            digits.startsWith("0084") -> "0" + digits.substring(4)
            digits.startsWith("84") && digits.length >= 11 -> "0" + digits.substring(2)
            else -> digits
        }
        return digits
    }

    fun isWhitelisted(normalized: String, rule: BlockRule): Boolean {
        if (normalized.isEmpty() || !rule.enabled) return false
        if (normalized.length != rule.digits) return false
        if (!normalized.startsWith(rule.prefix)) return false
        if (rule.allowlist.contains(normalized)) return true
        return rule.prefixAllowlist.any { normalized.startsWith(it) }
    }

    fun isBlocked(normalized: String, rule: BlockRule): Boolean {
        if (normalized.isEmpty() || !rule.enabled) return false
        if (isWhitelisted(normalized, rule)) return false
        return normalized.startsWith(rule.prefix) && normalized.length == rule.digits
    }

    /**
     * Quy tắc sẽ chặn số này, hoặc null nếu không chặn / được whitelist.
     * Whitelist (đúng số hoặc đầu số) của bất kỳ quy tắc khớp nào đều thắng,
     * giống hệt logic 2 lượt trong `evaluateNumber()` phía Dart.
     */
    fun findBlockingRule(normalized: String, rules: List<BlockRule>): BlockRule? {
        if (normalized.isEmpty()) return null
        val prefixMatches = rules.filter { rule ->
            rule.enabled &&
                normalized.startsWith(rule.prefix) &&
                normalized.length == rule.digits
        }
        if (prefixMatches.isEmpty()) return null
        if (prefixMatches.any { isWhitelisted(normalized, it) }) return null
        return prefixMatches.first()
    }
}
