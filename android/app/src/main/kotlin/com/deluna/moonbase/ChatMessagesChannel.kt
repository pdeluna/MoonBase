package com.deluna.moonbase

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * FCM chat notification channel. Created at activity start so the first push
 * has a high-importance private channel ready.
 *
 * Clear uses NotificationManager.cancel(tag, id). FCM posts with id 0 when
 * android.notification.notification_count / notification_id are unset — see
 * firebase-messaging CommonNotificationBuilder.getId (returns 0 by default)
 * and DisplayNotification.showNotification(tag, id, …).
 */
internal fun ensureChatMessagesChannel(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = context.getSystemService(NotificationManager::class.java) ?: return
    val channel = NotificationChannel(
        chatMessagesChannelId,
        chatMessagesChannelName,
        NotificationManager.IMPORTANCE_HIGH,
    )
    channel.description = chatMessagesChannelDescription
    channel.lockscreenVisibility = Notification.VISIBILITY_PRIVATE
    manager.createNotificationChannel(channel)
}

/** FCM channel for "asked where everyone is". Separate from chat mutes. */
internal fun ensureLocationRequestsChannel(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = context.getSystemService(NotificationManager::class.java) ?: return
    val channel = NotificationChannel(
        locationRequestsChannelId,
        locationRequestsChannelName,
        NotificationManager.IMPORTANCE_HIGH,
    )
    channel.description = locationRequestsChannelDescription
    channel.lockscreenVisibility = Notification.VISIBILITY_PRIVATE
    manager.createNotificationChannel(channel)
}

internal fun registerChatNotificationsChannel(
    messenger: BinaryMessenger,
    context: Context,
) {
    MethodChannel(messenger, chatNotificationsMethodChannel).setMethodCallHandler { call, result ->
        when (call.method) {
            "clearBase" -> {
                val baseId = call.argument<String>("baseId")?.trim().orEmpty()
                if (baseId.isEmpty()) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                val manager = context.getSystemService(NotificationManager::class.java)
                manager?.cancel(baseId, fcmDisplayNotificationId)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}

private const val locationRequestsChannelId = "location_requests_v1"
private const val locationRequestsChannelName = "Location requests"
private const val locationRequestsChannelDescription =
    "When someone in your base asks where everyone is."

private const val chatMessagesChannelId = "chat_messages_v1"
private const val chatMessagesChannelName = "Chat messages"
private const val chatMessagesChannelDescription = "Messages from your bases."
private const val chatNotificationsMethodChannel = "moonbase/chat_notifications"

/** Default id from CommonNotificationBuilder.getId when notification_id is absent. */
private const val fcmDisplayNotificationId = 0
