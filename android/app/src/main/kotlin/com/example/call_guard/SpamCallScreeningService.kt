package com.example.call_guard

import android.telecom.Call
import android.telecom.CallScreeningService

/**
 * Android gọi service này trước khi máy đổ chuông (khi app giữ vai trò
 * ROLE_CALL_SCREENING). Trả lời trong vòng 5 giây, nếu không hệ thống bỏ qua.
 */
class SpamCallScreeningService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        // Chỉ chặn cuộc gọi ĐẾN. Cuộc gọi đi tới số 028 11 số (số cố định thật)
        // phải được phép thực hiện bình thường.
        if (callDetails.callDirection != Call.Details.DIRECTION_INCOMING) {
            respondToCall(
                callDetails,
                CallScreeningService.CallResponse.Builder().build(),
            )
            return
        }

        val raw = callDetails.handle?.schemeSpecificPart.orEmpty()
        val normalized = SpamRules.normalize(raw)
        val blocked = SpamRules.isBlocked(normalized, RuleStore.load(this))

        if (blocked) {
            RuleStore.appendLog(this, raw, normalized, System.currentTimeMillis())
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
