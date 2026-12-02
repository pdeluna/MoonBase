package com.deluna.moonbase

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build

/**
 * FCM's default channel. Created at activity start, before any push is shown.
 * RingNotifier.ensureCallActivityChannel must match this id, name, description,
 * and importance.
 */
internal fun ensureCallActivityChannel(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = context.getSystemService(NotificationManager::class.java) ?: return
    val channel = NotificationChannel(
        channelId,
        channelName,
        NotificationManager.IMPORTANCE_DEFAULT,
    )
    channel.description = channelDescription
    manager.createNotificationChannel(channel)
}

private const val channelId = "call_activity"
private const val channelName = "Call activity"
private const val channelDescription = "Alerts about calls in your base."
