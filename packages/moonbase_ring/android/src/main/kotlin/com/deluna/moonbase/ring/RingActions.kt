package com.deluna.moonbase.ring

import android.content.Context

internal const val RING_WINDOW_MIN_MS = 10_000L
internal const val RING_WINDOW_MAX_MS = 30_000L

/**
 * Device-clock deadline for one ring. [expiresAtMs] is server time and only
 * identifies the ring. Same clamp as `ringDeadlineMs` in ring_message.dart.
 */
internal fun ringDeadlineMs(nowMs: Long, expiresAtMs: Long): Long {
    val remaining = (expiresAtMs - nowMs).coerceIn(RING_WINDOW_MIN_MS, RING_WINDOW_MAX_MS)
    return nowMs + remaining
}

internal object RingActions {
    fun show(context: Context, record: RingRecord) {
        val now = System.currentTimeMillis()
        RingRecords.pruneExpired(context, now)
        val stored = RingRecords.get(context, record.baseId, record.callId)
        if (stored != null && stored.expiresAtMs >= record.expiresAtMs) return
        // A duplicate returned above, so this deadline is written once.
        val ringing = record.copy(
            phase = PHASE_RINGING,
            deadlineMs = ringDeadlineMs(now, record.expiresAtMs),
        )
        RingRecords.put(context, ringing)
        RingNotifier.show(context, ringing)
    }

    fun cancel(context: Context, fields: RingFields, reason: String? = null) {
        val now = System.currentTimeMillis()
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record != null && record.expiresAtMs > fields.expiresAtMs) return
        if (record != null && record.expiresAtMs == fields.expiresAtMs) {
            if (!matchesRinging(record, fields)) return
            RingRecords.put(context, record.copy(phase = PHASE_CANCELLED))
            RingNotifier.cancelTimeout(context, storedFields(record))
            RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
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
            val previous = storedFields(record)
            RingRecords.put(context, cancelledRecord(fields, now))
            RingNotifier.cancelTimeout(context, previous)
            RingNotifier.endRing(
                context,
                record.baseId,
                record.callId,
                record.expiresAtMs,
            )
            return
        }
        RingRecords.put(context, cancelledRecord(fields, now))
    }

    fun decline(context: Context, fields: RingFields) {
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record == null) {
            RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
            return
        }
        if (!matchesRinging(record, fields)) return
        RingRecords.put(context, record.copy(phase = PHASE_DECLINED))
        RingNotifier.cancelTimeout(context, fields)
        RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
    }

    fun delete(context: Context, fields: RingFields) {
        // A delete near the deadline is the missed-call path, including when
        // removing the foreground notification delivers this intent.
        if (System.currentTimeMillis() >= fields.deadlineMs - 2_000L) {
            timeout(context, fields)
            return
        }
        val record = RingRecords.get(context, fields.baseId, fields.callId)
        if (record == null) {
            RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
            return
        }
        if (!matchesRinging(record, fields)) return
        RingRecords.put(context, record.copy(phase = PHASE_DISMISSED))
        RingNotifier.cancelTimeout(context, fields)
        RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
    }

    fun timeout(context: Context, fields: RingFields) {
        val record = RingRecords.get(context, fields.baseId, fields.callId) ?: return
        if (!matchesRinging(record, fields)) return
        RingRecords.remove(context, fields.baseId, fields.callId)
        RingNotifier.cancelTimeout(context, fields)
        RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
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
            RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
        } else if (matchesRinging(record, fields)) {
            RingRecords.put(context, record.copy(phase = PHASE_ACCEPTED))
            RingNotifier.cancelTimeout(context, fields)
            RingNotifier.endRing(context, fields.baseId, fields.callId, fields.expiresAtMs)
        }
        RingRecords.setPendingAccept(
            context,
            PendingAccept(
                fields.baseId,
                fields.callId,
                fields.expiresAtMs,
                System.currentTimeMillis(),
            ),
        )
    }

    private fun postsMissed(reason: String?): Boolean {
        return reason == "cancelled" || reason == "call_ended"
    }

    private fun storedFields(record: RingRecord): RingFields {
        return RingFields(
            record.baseId,
            record.callId,
            record.expiresAtMs,
            record.callerName,
            record.deadlineMs,
        )
    }

    private fun cancelledRecord(fields: RingFields, nowMs: Long): RingRecord {
        return RingRecord(
            baseId = fields.baseId,
            callId = fields.callId,
            expiresAtMs = fields.expiresAtMs,
            deadlineMs = nowMs + RING_WINDOW_MAX_MS,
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
