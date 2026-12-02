package com.deluna.moonbase.ring

import android.app.PendingIntent
import android.content.Context
import android.content.Intent

internal const val EXTRA_ACTION = "moonbase_ring_action"
internal const val EXTRA_KIND = "moonbase_ring_kind"
internal const val EXTRA_BASE_ID = "moonbase_ring_base_id"
internal const val EXTRA_CALL_ID = "moonbase_ring_call_id"
internal const val EXTRA_EXPIRES_AT = "moonbase_ring_expires_at"
internal const val EXTRA_DEADLINE = "moonbase_ring_deadline"
internal const val EXTRA_CALLER_NAME = "moonbase_ring_caller_name"
internal const val EXTRA_TITLE = "moonbase_ring_title"
internal const val EXTRA_BODY = "moonbase_ring_body"
internal const val EXTRA_LOCKED_CALL = "moonbase_ring_locked_call"
internal const val EXTRA_AUTO_ACCEPT = "moonbase_ring_auto_accept"

internal const val ACTION_ACCEPT = "accept"
internal const val ACTION_OPEN_BASE = "open_base"

internal const val KIND_DECLINE = "decline"
internal const val KIND_DELETE = "delete"
internal const val KIND_TIMEOUT = "timeout"

internal const val ACTION_ACCEPT_CODE = "accept"
internal const val ACTION_DECLINE_CODE = "decline"
internal const val ACTION_DELETE_CODE = "delete"
internal const val ACTION_TIMEOUT_CODE = "timeout"
internal const val ACTION_FULL_SCREEN_CODE = "full_screen"
internal const val ACTION_CONTENT_CODE = "content"
internal const val ACTION_MISSED_CODE = "missed"

internal data class RingFields(
    val baseId: String,
    val callId: String,
    val expiresAtMs: Long,
    val callerName: String,
    val deadlineMs: Long,
)

internal fun Intent.putRingFields(fields: RingFields): Intent {
    putExtra(EXTRA_BASE_ID, fields.baseId)
    putExtra(EXTRA_CALL_ID, fields.callId)
    putExtra(EXTRA_EXPIRES_AT, fields.expiresAtMs)
    putExtra(EXTRA_CALLER_NAME, fields.callerName)
    putExtra(EXTRA_DEADLINE, fields.deadlineMs)
    return this
}

internal fun Intent.ringFields(): RingFields? {
    val baseId = getStringExtra(EXTRA_BASE_ID)?.takeIf { it.isNotEmpty() } ?: return null
    val callId = getStringExtra(EXTRA_CALL_ID)?.takeIf { it.isNotEmpty() } ?: return null
    if (!hasExtra(EXTRA_EXPIRES_AT)) return null
    val expiresAtMs = getLongExtra(EXTRA_EXPIRES_AT, 0L)
    val deadlineMs = if (hasExtra(EXTRA_DEADLINE)) {
        getLongExtra(EXTRA_DEADLINE, expiresAtMs)
    } else {
        expiresAtMs
    }
    return RingFields(
        baseId = baseId,
        callId = callId,
        expiresAtMs = expiresAtMs,
        callerName = getStringExtra(EXTRA_CALLER_NAME) ?: "",
        deadlineMs = deadlineMs,
    )
}

internal fun requestCode(baseId: String, callId: String, action: String): Int {
    var hash = action.hashCode()
    hash = 31 * hash + baseId.hashCode()
    hash = 31 * hash + callId.hashCode()
    return hash and 0x7fffffff
}

internal fun pendingFlags(): Int {
    return PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
}

internal fun launchActivityIntent(context: Context): Intent {
    val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        ?: Intent(Intent.ACTION_MAIN).setPackage(context.packageName)
    return Intent(launch).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_SINGLE_TOP or
            Intent.FLAG_ACTIVITY_CLEAR_TOP
    }
}

internal fun acceptActivityIntent(
    context: Context,
    fields: RingFields,
    lockedCall: Boolean = false,
): Intent {
    return launchActivityIntent(context).apply {
        putExtra(EXTRA_ACTION, ACTION_ACCEPT)
        putRingFields(fields)
        if (lockedCall) putExtra(EXTRA_LOCKED_CALL, true)
    }
}

/** Notification Answer: opens the ring screen and accepts without a drag. */
internal fun autoAcceptIntent(context: Context, fields: RingFields): Intent {
    return Intent(context, RingFullScreenActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        putRingFields(fields)
        putExtra(EXTRA_AUTO_ACCEPT, true)
    }
}

internal fun missedActivityIntent(context: Context, baseId: String): Intent {
    return launchActivityIntent(context).apply {
        putExtra(EXTRA_ACTION, ACTION_OPEN_BASE)
        putExtra(EXTRA_BASE_ID, baseId)
    }
}

internal fun fullScreenIntent(context: Context, record: RingRecord): Intent {
    return Intent(context, RingFullScreenActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        putRingFields(
            RingFields(
                record.baseId,
                record.callId,
                record.expiresAtMs,
                record.callerName,
                record.deadlineMs,
            ),
        )
        putExtra(EXTRA_TITLE, record.title)
        putExtra(EXTRA_BODY, record.body)
    }
}

internal fun broadcastIntent(context: Context, kind: String, fields: RingFields): Intent {
    return Intent(context, RingBroadcastReceiver::class.java).apply {
        putExtra(EXTRA_KIND, kind)
        putRingFields(fields)
    }
}

internal fun activityPendingIntent(
    context: Context,
    request: Int,
    intent: Intent,
): PendingIntent {
    return PendingIntent.getActivity(context, request, intent, pendingFlags())
}

internal fun broadcastPendingIntent(
    context: Context,
    request: Int,
    intent: Intent,
): PendingIntent {
    return PendingIntent.getBroadcast(context, request, intent, pendingFlags())
}
