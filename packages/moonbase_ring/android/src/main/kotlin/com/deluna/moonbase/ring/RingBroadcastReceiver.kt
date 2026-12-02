package com.deluna.moonbase.ring

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Decline, swipe-away, and the timeout alarm. None of these start an activity. */
class RingBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val fields = intent.ringFields() ?: return
        when (intent.getStringExtra(EXTRA_KIND)) {
            KIND_DECLINE -> RingActions.decline(context, fields)
            KIND_DELETE -> RingActions.delete(context, fields)
            KIND_TIMEOUT -> RingActions.timeout(context, fields)
        }
    }
}
