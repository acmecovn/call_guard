package com.example.call_guard

import android.telecom.Call
import android.telecom.CallScreeningService

/**
 * Android gọi service này trước khi máy đổ chuông (khi app giữ vai trò
 * ROLE_CALL_SCREENING). Trả lời trong vòng 5 giây, nếu không hệ thống bỏ qua.
 *
 * Chỉ chặn cuộc gọi ĐẾN. Cuộc gọi đi không bị ảnh hưởng.
 */
class SpamCallScreeningService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        if (callDetails.callDirection != Call.Details.DIRECTION_INCOMING) {
            respondToCall(
                callDetails,
                CallScreeningService.CallResponse.Builder().build(),
            )
            return
        }

        val raw = callDetails.handle?.schemeSpecificPart.orEmpty()
        val normalized = SpamRules.normalize(raw)
        val rules = RuleStore.loadRules(this)

        val matched = SpamRules.findBlockingRule(normalized, rules)
        val blocked = matched != null

        if (blocked && matched != null) {
            RuleStore.appendLog(
                this,
                raw,
                normalized,
                System.currentTimeMillis(),
                matched.prefix,
                matched.label,
            )
        }

        val response = CallScreeningService.CallResponse.Builder()
            .setDisallowCall(blocked)
            .setRejectCall(blocked)
            .setSilenceCall(false)
            .setSkipCallLog(false)
            .setSkipNotification(blocked)
            .build()

        respondToCall(callDetails, response)
    }
}
