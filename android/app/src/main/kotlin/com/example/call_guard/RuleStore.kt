package com.example.call_guard

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

private const val PREFS = "call_guard"
private const val KEY_RULES = "rules"
private const val KEY_LOG = "log"
private const val MAX_LOG = 100

/** Đầu số cố định được miễn chặn mặc định cho quy tắc 028 (ví dụ nhà mạng). */
private val DEFAULT_028_PREFIX_WHITELIST = setOf("02873", "028228")

/** Một quy tắc chặn duy nhất (ví dụ: "028, 11 chữ số"). */
data class BlockRule(
    val id: String,
    val label: String,
    val enabled: Boolean = true,
    val prefix: String = "028",
    val digits: Int = 11,
    val allowlist: Set<String> = emptySet(),
    val prefixAllowlist: Set<String> = emptySet(),
) {
    fun toMap(): Map<String, Any?> = hashMapOf<String, Any?>(
        "id" to id,
        "label" to label,
        "enabled" to enabled,
        "prefix" to prefix,
        "digits" to digits,
        "allowlist" to allowlist.toList(),
        "prefixAllowlist" to prefixAllowlist.toList(),
    )
}

/** Một cuộc gọi đã bị chặn, kèm theo quy tắc đã khớp. */
data class BlockedCall(
    val number: String,
    val normalized: String,
    val time: Long,
    val rulePrefix: String? = null,
    val ruleLabel: String? = null,
) {
    fun toMap(): Map<String, Any?> = hashMapOf<String, Any?>(
        "number" to number,
        "normalized" to normalized,
        "time" to time,
        "rulePrefix" to rulePrefix,
        "ruleLabel" to ruleLabel,
    )
}

object RuleStore {
    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Quy tắc đã sắp xếp: quy tắc bật lên trước, giữ thứ tự thêm của từng nhóm. */
    fun loadRules(context: Context): List<BlockRule> {
        val raw = prefs(context).getString(KEY_RULES, null)
        if (raw == null || raw.isBlank()) return defaultRules()
        val result = ArrayList<BlockRule>()
        var sawWhitelistField = false
        try {
            val array = JSONArray(raw)
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val id = item.optString("id")
                val label = item.optString("label")
                val enabled = item.optBoolean("enabled", true)
                val prefix = item.optString("prefix", "028")
                val digits = item.optInt("digits", 11).coerceIn(2, 15)
                val allow = mutableSetOf<String>()
                val allowArray = item.optJSONArray("allowlist")
                if (allowArray != null) {
                    for (i in 0 until allowArray.length()) {
                        val s = allowArray.optString(i)
                        if (s.isNotBlank()) allow.add(s)
                    }
                }
                if (item.has("prefixAllowlist")) sawWhitelistField = true
                val prefixAllow = mutableSetOf<String>()
                val prefixArray = item.optJSONArray("prefixAllowlist")
                if (prefixArray != null) {
                    for (i in 0 until prefixArray.length()) {
                        val s = prefixArray.optString(i)
                            .filter { it in '0'..'9' }
                        if (s.isNotEmpty()) prefixAllow.add(s)
                    }
                }
                result.add(
                    BlockRule(
                        id = if (id.isNotBlank()) id else index.toString(),
                        label = if (label.isNotBlank()) label else prefix,
                        enabled = enabled,
                        prefix = prefix.filter { it in '0'..'9' }.take(6),
                        digits = digits,
                        allowlist = allow,
                        prefixAllowlist = prefixAllow,
                    ),
                )
            }
        } catch (_: Exception) {
            return defaultRules()
        }
        if (result.isEmpty()) return defaultRules()
        // Migration: dữ liệu cũ chưa có trường prefixAllowlist thì tự thêm
        // whitelist mặc định cho quy tắc 028/11 số.
        if (!sawWhitelistField) {
            return result.map { rule ->
                if (rule.prefix == "028" && rule.digits == 11) {
                    rule.copy(
                        prefixAllowlist =
                            rule.prefixAllowlist + DEFAULT_028_PREFIX_WHITELIST,
                    )
                } else {
                    rule
                }
            }
        }
        return result
    }

    private fun defaultRules(): List<BlockRule> = listOf(
        BlockRule(
            id = "1",
            label = "028 TP.HCM",
            enabled = true,
            prefix = "028",
            digits = 11,
            prefixAllowlist = DEFAULT_028_PREFIX_WHITELIST,
        ),
        BlockRule(
            id = "2",
            label = "027...",
            enabled = false,
            prefix = "027",
            digits = 11,
        ),
    )

    fun saveRules(context: Context, rules: List<BlockRule>) {
        val array = JSONArray()
        for (rule in rules) {
            array.put(
                JSONObject()
                    .put("id", rule.id)
                    .put("label", rule.label)
                    .put("enabled", rule.enabled)
                    .put("prefix", rule.prefix)
                    .put("digits", rule.digits)
                    .put(
                        "allowlist",
                        JSONArray(rule.allowlist.toList()),
                    )
                    .put(
                        "prefixAllowlist",
                        JSONArray(rule.prefixAllowlist.toList()),
                    ),
            )
        }
        prefs(context).edit().putString(KEY_RULES, array.toString()).apply()
    }

    fun loadLog(context: Context): List<BlockedCall> {
        val raw = prefs(context).getString(KEY_LOG, null)
        if (raw == null || raw.isBlank()) return emptyList<BlockedCall>()
        val result = ArrayList<BlockedCall>()
        try {
            val array = JSONArray(raw)
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                result.add(
                    BlockedCall(
                        number = item.optString("number"),
                        normalized = item.optString("normalized"),
                        time = item.optLong("time"),
                        rulePrefix = item.optString("rulePrefix", null)
                            .takeIf { it.isNotBlank() },
                        ruleLabel = item.optString("ruleLabel", null)
                            .takeIf { it.isNotBlank() },
                    ),
                )
            }
        } catch (_: Exception) {
            // Dữ liệu hỏng thì coi như nhật ký rỗng.
        }
        return result
    }

    @Synchronized
    fun appendLog(
        context: Context,
        number: String,
        normalized: String,
        time: Long,
        rulePrefix: String? = null,
        ruleLabel: String? = null,
    ) {
        val entries = ArrayList(loadLog(context))
        entries.add(
            0,
            BlockedCall(number, normalized, time, rulePrefix, ruleLabel),
        )
        val array = JSONArray()
        val limit = entries.size.coerceAtMost(MAX_LOG)
        for (i in 0 until limit) {
            array.put(entries[i].toMap())
        }
        prefs(context).edit().putString(KEY_LOG, array.toString()).apply()
    }

    fun clearLog(context: Context) {
        prefs(context).edit().remove(KEY_LOG).apply()
    }
}
