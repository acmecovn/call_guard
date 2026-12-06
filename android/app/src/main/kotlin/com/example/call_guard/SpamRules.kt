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

    fun isBlocked(normalized: String, rule: BlockRule): Boolean {
        if (normalized.isEmpty() || !rule.enabled) return false
        if (rule.allowlist.contains(normalized)) return false
        return normalized.startsWith(rule.prefix) && normalized.length == rule.digits
    }
}
