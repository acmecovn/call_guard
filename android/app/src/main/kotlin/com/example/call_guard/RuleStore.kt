package com.example.call_guard

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Một quy tắc chặn duy nhất (ví dụ: "028, 11 chữ số"). */
data class BlockRule(
    val id: String,
    val label: String,
    val enabled: Boolean = true,
    val prefix: String = "028",
    val digits: Int = 11,
    val allowlist: Set<String> = emptySet(),
) {
    fun toMap(): Map<String, Any?> = hashMapOf<String, Any?>(
        "id" to id,
        "label" to label,
        "enabled" to enabled,
        "prefix" to prefix,
        "digits" to digits,
        "allowlist" to allowlist.toList(),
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
    private const val PREFS = "call_guard"
    private const val KEY_RULES = "rules"
    private const val KEY_LOG = "log"
    private const val MAX_LOG = 100

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Quy tắc đã sắp xếp: quy tắc bật lên trước, giữ thứ tự thêm của từng nhóm. */
    fun loadRules(context: Context): List<BlockRule> {
        val raw = prefs(context).getString(KEY_RULES)
        return if (raw.isNullOrBlank()) {
            defaultRules()
        } else {
            val result = ArrayList<BlockRule>()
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
                    result.add(
                        BlockRule(
                            id = if (id.isNotBlank()) id else index.toString(),
                            label = if (label.isNotBlank()) label else prefix,
                            enabled = enabled,
                            prefix = prefix.filter { it in '0'..'9' }.take(6),
                            digits = digits,
                            allowlist = allow,
                        ),
                    )
                }
            } catch (_: Exception) {
                return defaultRules()
            }
            if (result.isNotEmpty()) result else defaultRules()
        }
    }

    private fun defaultRules(): List<BlockRule> = listOf(
        BlockRule(
            id = "1",
            label = "028 TP.HCM",
            enabled = true,
            prefix = "028",
            digits = 11,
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
                    ),
            )
        }
        prefs(context).edit().putString(KEY_RULES, array.toString()).apply()
    }

    fun loadLog(context: Context): List<BlockedCall> {
        val raw = prefs(context).getString(KEY_LOG)
        return if (raw.isNullOrBlank()) {
            emptyList<BlockedCall>()
        } else {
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
            result
        }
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
        for (entry in entries.take(MAX_LOG)) {
            array.put(entry.toMap())
        }
        prefs(context).edit().putString(KEY_LOG, array.toString()).apply()
    }

    fun clearLog(context: Context) {
        prefs(context).edit().remove(KEY_LOG).apply()
    }
}
