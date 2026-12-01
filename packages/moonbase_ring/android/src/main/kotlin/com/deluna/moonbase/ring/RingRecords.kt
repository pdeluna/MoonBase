package com.deluna.moonbase.ring

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

internal const val PHASE_RINGING = "ringing"
internal const val PHASE_ACCEPTED = "accepted"
internal const val PHASE_DECLINED = "declined"
internal const val PHASE_CANCELLED = "cancelled"
internal const val PHASE_DISMISSED = "dismissed"

internal data class RingRecord(
    val baseId: String,
    val callId: String,
    val expiresAtMs: Long,
    val callerName: String,
    val title: String,
    val body: String,
    val phase: String,
)

internal data class PendingAccept(
    val baseId: String,
    val callId: String,
    val expiresAtMs: Long,
)

/**
 * The ring record and the two pending launches, in app-private prefs.
 * [commit] so a killed process still sees the write.
 *
 * [listen] is in-process only. [RingFullScreenActivity] uses it to finish
 * when its record leaves ringing. A killed process takes that activity with
 * it; the timeout alarm reads prefs and does not use the listener.
 */
internal object RingRecords {
    private const val PREFS = "moonbase_ring"
    private const val PENDING_ACCEPT_BASE = "pending_accept_base"
    private const val PENDING_ACCEPT_CALL = "pending_accept_call"
    private const val PENDING_ACCEPT_EXPIRES = "pending_accept_expires"
    private const val PENDING_BASE_OPEN = "pending_base_open"
    private const val PRUNE_AFTER_MS = 10 * 60 * 1000L

    fun interface Listener {
        fun onChanged(baseId: String, callId: String)
    }

    private val listeners = java.util.concurrent.CopyOnWriteArrayList<Listener>()

    fun listen(listener: Listener) {
        listeners.add(listener)
    }

    fun unlisten(listener: Listener) {
        listeners.remove(listener)
    }

    fun get(context: Context, baseId: String, callId: String): RingRecord? {
        val raw = prefs(context).getString(recordKey(baseId, callId), null) ?: return null
        return decode(raw)
    }

    fun put(context: Context, record: RingRecord) {
        prefs(context).edit().putString(recordKey(record.baseId, record.callId), encode(record)).commit()
        dispatch(record.baseId, record.callId)
    }

    fun remove(context: Context, baseId: String, callId: String) {
        prefs(context).edit().remove(recordKey(baseId, callId)).commit()
        dispatch(baseId, callId)
    }

    /** Drops ring records whose expiry is more than 10 minutes ago. */
    fun pruneExpired(context: Context, nowMs: Long) {
        val cutoff = nowMs - PRUNE_AFTER_MS
        val stale = mutableListOf<RingRecord>()
        for ((key, value) in prefs(context).all) {
            if (!key.startsWith("ring/")) continue
            val record = (value as? String)?.let { decode(it) } ?: continue
            if (record.expiresAtMs < cutoff) stale.add(record)
        }
        for (record in stale) {
            remove(context, record.baseId, record.callId)
        }
    }

    fun setPendingAccept(context: Context, accept: PendingAccept) {
        prefs(context).edit()
            .putString(PENDING_ACCEPT_BASE, accept.baseId)
            .putString(PENDING_ACCEPT_CALL, accept.callId)
            .putLong(PENDING_ACCEPT_EXPIRES, accept.expiresAtMs)
            .commit()
    }

    fun readAndClearPendingAccept(context: Context): PendingAccept? {
        val store = prefs(context)
        val baseId = store.getString(PENDING_ACCEPT_BASE, null)
        val callId = store.getString(PENDING_ACCEPT_CALL, null)
        if (baseId.isNullOrEmpty() || callId.isNullOrEmpty() || !store.contains(PENDING_ACCEPT_EXPIRES)) {
            return null
        }
        val expiresAtMs = store.getLong(PENDING_ACCEPT_EXPIRES, 0L)
        store.edit()
            .remove(PENDING_ACCEPT_BASE)
            .remove(PENDING_ACCEPT_CALL)
            .remove(PENDING_ACCEPT_EXPIRES)
            .commit()
        return PendingAccept(baseId, callId, expiresAtMs)
    }

    fun setPendingBaseOpen(context: Context, baseId: String) {
        prefs(context).edit().putString(PENDING_BASE_OPEN, baseId).commit()
    }

    fun readAndClearPendingBaseOpen(context: Context): String? {
        val store = prefs(context)
        val baseId = store.getString(PENDING_BASE_OPEN, null)
        if (baseId.isNullOrEmpty()) return null
        store.edit().remove(PENDING_BASE_OPEN).commit()
        return baseId
    }

    private fun dispatch(baseId: String, callId: String) {
        for (listener in listeners) {
            listener.onChanged(baseId, callId)
        }
    }

    private fun prefs(context: Context): SharedPreferences {
        return context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    private fun recordKey(baseId: String, callId: String): String {
        return "ring/${baseId.length}/$baseId/${callId.length}/$callId"
    }

    private fun encode(record: RingRecord): String {
        return JSONObject()
            .put("baseId", record.baseId)
            .put("callId", record.callId)
            .put("expiresAtMs", record.expiresAtMs)
            .put("callerName", record.callerName)
            .put("title", record.title)
            .put("body", record.body)
            .put("phase", record.phase)
            .toString()
    }

    private fun decode(raw: String): RingRecord? {
        return try {
            val json = JSONObject(raw)
            val baseId = json.getString("baseId")
            val callId = json.getString("callId")
            if (baseId.isEmpty() || callId.isEmpty()) return null
            RingRecord(
                baseId = baseId,
                callId = callId,
                expiresAtMs = json.getLong("expiresAtMs"),
                callerName = json.optString("callerName"),
                title = json.optString("title"),
                body = json.optString("body"),
                phase = json.getString("phase"),
            )
        } catch (_: Exception) {
            null
        }
    }
}
