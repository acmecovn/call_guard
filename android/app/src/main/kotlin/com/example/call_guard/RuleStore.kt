package com.example.call_guard

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** Quy tắc chặn, lưu trong SharedPreferences để dịch vụ và giao diện dùng chung. */
data class BlockRule(
    val enabled: Boolean = true,
    val prefix: String = "028",
    val digits: Int = 11,
    val allowlist: Set<String> = emptySet(),
)

data class BlockedCall(
    val number: String,
    val normalized: String,
    val time: Long,
) {
    fun toMap(): HashMap<String, Any> = hashMapOf(
        "number" to number,
        "normalized" to normalized,
        "time" to time,
    )
}

object RuleStore {
    private const val PREFS = "call_guard"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_PREFIX = "prefix"
    private const val KEY_DIGITS = "digits"
    private const val KEY_ALLOWLIST = "allowlist"
    private const val KEY_LOG = "log"
    private const val MAX_LOG = 100

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun load(context: Context): BlockRule {
        val prefs = prefs(context)
        val prefix = prefs.getString(KEY_PREFIX, null)
            ?.filter { it in '0'..'9' }
            ?.take(6)
            ?.takeIf { it.isNotEmpty() }
            ?: "028"
        return BlockRule(
            enabled = prefs.getBoolean(KEY_ENABLED, true),
            prefix = prefix,
            digits = prefs.getInt(KEY_DIGITS, 11).coerceIn(2, 15),
            allowlist = prefs.getStringSet(KEY_ALLOWLIST, emptySet())?.toSet()
                ?: emptySet(),
        )
    }

    fun save(context: Context, rule: BlockRule) {
        prefs(context).edit()
            .putBoolean(KEY_ENABLED, rule.enabled)
            .putString(KEY_PREFIX, rule.prefix)
            .putInt(KEY_DIGITS, rule.digits)
            .putStringSet(KEY_ALLOWLIST, rule.allowlist)
            .apply()
    }

    fun loadLog(context: Context): List<BlockedCall> {
        val raw = prefs(context).getString(KEY_LOG, null) ?: return emptyList()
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
                    ),
                )
            }
        } catch (_: Exception) {
            // Dữ liệu hỏng thì coi như nhật ký rỗng.
        }
        return result
    }

    @Synchronized
    fun appendLog(context: Context, number: String, normalized: String, time: Long) {
        val entries = ArrayList(loadLog(context))
        entries.add(0, BlockedCall(number, normalized, time))
        val array = JSONArray()
        for (entry in entries.take(MAX_LOG)) {
            array.put(
                JSONObject()
                    .put("number", entry.number)
                    .put("normalized", entry.normalized)
                    .put("time", entry.time),
            )
        }
        prefs(context).edit().putString(KEY_LOG, array.toString()).apply()
    }

    fun clearLog(context: Context) {
        prefs(context).edit().remove(KEY_LOG).apply()
    }
}
