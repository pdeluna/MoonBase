package com.deluna.moonbase.ring

import android.content.Context

internal object RingActions {
    fun show(context: Context, record: RingRecord) {
        RingRecords.pruneExpired(context, System.currentTimeMillis())
        val stored = RingRecords.get(context, record.baseId, record.callId)
        if (stored != null && stored.expiresAtMs >= record.expiresAtMs) return
        val ringing = record.copy(phase = PHASE_RINGING)
        RingRecords.put(context, ringing)
        RingNotifier.show(context, ringing)
    }

    fun cancel(context: Context, fields: RingFields, reason: String? = null) {
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record != null && record.expiresAtMs > fields.expiresAtMs) return
        if (record != null && record.expiresAtMs == fields.expiresAtMs) {
            if (!matchesRinging(record, fields)) return
            RingRecords.put(context, record.copy(phase = PHASE_CANCELLED))
            RingNotifier.cancelTimeout(context, fields)
            RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
            if (postsMissed(reason)) {
                RingNotifier.showMissed(
                    context,
                    fields.baseId,
                    fields.callId,
                    record.callerName,
                )
            }
            return
        }
        // No record, or an older one. The tombstone makes a late ring a no-op.
        if (record != null && record.phase == PHASE_RINGING) {
            val previous = RingFields(
                record.baseId,
                record.callId,
                record.expiresAtMs,
                record.callerName,
            )
            RingRecords.put(context, cancelledRecord(fields))
            RingNotifier.cancelTimeout(context, previous)
            RingNotifier.cancelNotification(context, record.baseId, record.callId)
            return
        }
        RingRecords.put(context, cancelledRecord(fields))
    }

    fun decline(context: Context, fields: RingFields) {
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record == null) {
            RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
            return
        }
        if (!matchesRinging(record, fields)) return
        RingRecords.put(context, record.copy(phase = PHASE_DECLINED))
        RingNotifier.cancelTimeout(context, fields)
        RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
    }

    fun delete(context: Context, fields: RingFields) {
        // setTimeoutAfter clears the notification and delivers this delete intent.
        if (System.currentTimeMillis() >= fields.expiresAtMs - 2_000L) {
            timeout(context, fields)
            return
        }
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record == null) {
            RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
            return
        }
        if (!matchesRinging(record, fields)) return
        RingRecords.put(context, record.copy(phase = PHASE_DISMISSED))
        RingNotifier.cancelTimeout(context, fields)
    }

    fun timeout(context: Context, fields: RingFields) {
        val record = RingRecords.get(context, fields.baseId, fields.callId) ?: return
        if (!matchesRinging(record, fields)) return
        RingRecords.remove(context, fields.baseId, fields.callId)
        RingNotifier.cancelTimeout(context, fields)
        RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
        RingNotifier.showMissed(context, fields.baseId, fields.callId, record.callerName)
    }

    /**
     * Records the accept and, when the stored ring is still this one, stops it.
     * A missing record still records the pending accept. The activity is
     * already opening: the server decides whether the call is live.
     */
    fun accept(context: Context, fields: RingFields) {
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record == null) {
            RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
        } else if (matchesRinging(record, fields)) {
            RingRecords.put(context, record.copy(phase = PHASE_ACCEPTED))
            RingNotifier.cancelTimeout(context, fields)
            RingNotifier.cancelNotification(context, fields.baseId, fields.callId)
        }
        RingRecords.setPendingAccept(
            context,
            PendingAccept(fields.baseId, fields.callId, fields.expiresAtMs),
        )
    }

    private fun postsMissed(reason: String?): Boolean {
        return reason == "cancelled" || reason == "call_ended"
    }

    private fun cancelledRecord(fields: RingFields): RingRecord {
        return RingRecord(
            baseId = fields.baseId,
            callId = fields.callId,
            expiresAtMs = fields.expiresAtMs,
            callerName = "",
            title = "",
            body = "",
            phase = PHASE_CANCELLED,
        )
    }

    private fun matchesRinging(record: RingRecord, fields: RingFields): Boolean {
        return record.phase == PHASE_RINGING &&
            record.baseId == fields.baseId &&
            record.callId == fields.callId &&
            record.expiresAtMs == fields.expiresAtMs
    }
}
