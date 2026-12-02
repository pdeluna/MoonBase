package com.deluna.moonbase.ring

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import com.deluna.moonbase.ring.R

internal const val RING_CHANNEL_ID = "ring_default_v1"
private const val RING_CHANNEL_NAME = "Incoming rings"
private const val RING_CHANNEL_DESCRIPTION = "Rings when someone calls you."

internal const val RING_SERVICE_CHANNEL_ID = "ring_service_v1"
private const val RING_SERVICE_CHANNEL_NAME = "Ringing"
private const val RING_SERVICE_CHANNEL_DESCRIPTION = "Shown while your phone is ringing."

private const val CALL_ACTIVITY_CHANNEL_ID = "call_activity"
private const val CALL_ACTIVITY_CHANNEL_NAME = "Call activity"
private const val CALL_ACTIVITY_CHANNEL_DESCRIPTION = "Alerts about calls in your base."

internal object RingNotifier {
    private const val TAG = "MoonBaseRing"

    private val handler = Handler(Looper.getMainLooper())
    private val timeoutRunnables = mutableMapOf<String, Runnable>()

    fun show(context: Context, record: RingRecord) {
        val app = context.applicationContext
        ensureRingChannel(app)
        ensureServiceChannel(app)
        val fields = fieldsOf(record)
        // Both paths. The service notification is not removed by setTimeoutAfter,
        // so the missed notice is this handler plus the timeout alarm.
        scheduleTimeout(app, fields)
        if (RingService.start(app, record)) return
        postFallback(app, record)
    }

    /**
     * Stops the service when it is playing this ring. Otherwise removes the
     * fallback notification. A newer ring for the same call is left alone.
     */
    fun endRing(context: Context, baseId: String, callId: String, expiresAtMs: Long) {
        if (RingService.stopIfMatch(context, baseId, callId, expiresAtMs)) return
        if (RingService.ownsNotification(baseId, callId)) return
        manager(context)?.cancel(ringNotificationId(baseId, callId))
    }

    internal fun serviceNotification(context: Context, record: RingRecord): Notification {
        ensureServiceChannel(context)
        return buildNotification(context, record, RING_SERVICE_CHANNEL_ID, insistent = false)
    }

    private fun postFallback(context: Context, record: RingRecord) {
        val manager = manager(context) ?: return
        Log.w(TAG, "Ring service did not start; posting the sounding notification")
        val notification = buildNotification(
            context,
            record,
            RING_CHANNEL_ID,
            insistent = true,
        )
        manager.notify(ringNotificationId(record.baseId, record.callId), notification)
    }

    fun showMissed(context: Context, baseId: String, callId: String, callerName: String) {
        val app = context.applicationContext
        ensureCallActivityChannel(app)
        val manager = manager(app) ?: return
        val open = activityPendingIntent(
            app,
            requestCode(baseId, callId, ACTION_MISSED_CODE),
            missedActivityIntent(app, baseId),
        )
        val notification = NotificationCompat.Builder(app, CALL_ACTIVITY_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_ring_notification)
            .setContentTitle("Missed call from $callerName")
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        manager.notify(missedNotificationId(baseId, callId), notification)
    }

    fun cancelTimeout(context: Context, fields: RingFields) {
        val key = timeoutKey(fields)
        timeoutRunnables.remove(key)?.let { handler.removeCallbacks(it) }
        val alarm = context.applicationContext.getSystemService(AlarmManager::class.java) ?: return
        alarm.cancel(timeoutPendingIntent(context.applicationContext, fields))
    }

    private fun scheduleTimeout(context: Context, fields: RingFields) {
        cancelTimeout(context, fields)
        val key = timeoutKey(fields)
        val runnable = Runnable {
            timeoutRunnables.remove(key)
            RingActions.timeout(context, fields)
        }
        timeoutRunnables[key] = runnable
        val now = System.currentTimeMillis()
        val delay = fields.deadlineMs - now
        if (delay <= 0L) {
            handler.post(runnable)
        } else {
            handler.postDelayed(runnable, delay)
        }
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        alarm.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            fields.deadlineMs,
            timeoutPendingIntent(context, fields),
        )
    }

    private fun timeoutPendingIntent(context: Context, fields: RingFields): PendingIntent {
        return broadcastPendingIntent(
            context,
            requestCode(fields.baseId, fields.callId, ACTION_TIMEOUT_CODE),
            broadcastIntent(context, KIND_TIMEOUT, fields),
        )
    }

    private fun acceptIntent(context: Context, fields: RingFields): PendingIntent {
        return activityPendingIntent(
            context,
            requestCode(fields.baseId, fields.callId, ACTION_ACCEPT_CODE),
            acceptActivityIntent(
                context,
                fields,
                lockedCall = RingRecords.answerWithoutUnlocking(context),
            ),
        )
    }

    private fun declineIntent(context: Context, fields: RingFields): PendingIntent {
        return broadcastPendingIntent(
            context,
            requestCode(fields.baseId, fields.callId, ACTION_DECLINE_CODE),
            broadcastIntent(context, KIND_DECLINE, fields),
        )
    }

    private fun deleteIntent(context: Context, fields: RingFields): PendingIntent {
        return broadcastPendingIntent(
            context,
            requestCode(fields.baseId, fields.callId, ACTION_DELETE_CODE),
            broadcastIntent(context, KIND_DELETE, fields),
        )
    }

    private fun contentIntent(context: Context, record: RingRecord): PendingIntent {
        return activityPendingIntent(
            context,
            requestCode(record.baseId, record.callId, ACTION_CONTENT_CODE),
            fullScreenIntent(context, record),
        )
    }

    private fun fullScreenPending(context: Context, record: RingRecord): PendingIntent? {
        if (!canUseFullScreen(context)) return null
        return activityPendingIntent(
            context,
            requestCode(record.baseId, record.callId, ACTION_FULL_SCREEN_CODE),
            fullScreenIntent(context, record),
        )
    }

    private fun canUseFullScreen(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        return manager(context)?.canUseFullScreenIntent() == true
    }

    private fun buildNotification(
        context: Context,
        record: RingRecord,
        channelId: String,
        insistent: Boolean,
    ): Notification {
        val fields = fieldsOf(record)
        val fullScreen = fullScreenPending(context, record)
        // Android rejects CallStyle unless the notification belongs to a
        // foreground service or carries a full-screen intent. The service
        // path is a phone-call foreground service, so it always qualifies.
        // The fallback qualifies only when the full-screen intent is set.
        val useCallStyle = !insistent || fullScreen != null
        val decline = declineIntent(context, fields)
        val accept = acceptIntent(context, fields)
        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_ring_notification)
            .setContentTitle(record.title)
            .setContentText(record.body)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(contentIntent(context, record))
            .setDeleteIntent(deleteIntent(context, fields))
            .apply {
                if (useCallStyle) {
                    val caller = Person.Builder()
                        .setName(record.callerName.ifBlank { "MoonBase" })
                        .setImportant(true)
                        .build()
                    setStyle(
                        NotificationCompat.CallStyle.forIncomingCall(caller, decline, accept),
                    )
                    addPerson(caller)
                } else {
                    addAction(NotificationCompat.Action.Builder(0, "Decline", decline).build())
                    addAction(NotificationCompat.Action.Builder(0, "Accept", accept).build())
                }
                fullScreen?.let { setFullScreenIntent(it, true) }
                if (insistent) {
                    setTimeoutAfter(record.deadlineMs - System.currentTimeMillis())
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                        setSound(ringtoneUri())
                    }
                }
            }
            .build()
        if (insistent) {
            notification.flags = notification.flags or android.app.Notification.FLAG_INSISTENT
        }
        return notification
    }

    private fun fieldsOf(record: RingRecord): RingFields {
        return RingFields(
            record.baseId,
            record.callId,
            record.expiresAtMs,
            record.callerName,
            record.deadlineMs,
        )
    }

    private fun ensureRingChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = manager(context) ?: return
        val channel = NotificationChannel(
            RING_CHANNEL_ID,
            RING_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        )
        channel.description = RING_CHANNEL_DESCRIPTION
        channel.setSound(
            ringtoneUri(),
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        channel.setBypassDnd(false)
        channel.lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        channel.enableVibration(true)
        channel.vibrationPattern = longArrayOf(0, 1000, 1000)
        manager.createNotificationChannel(channel)
    }

    /** Silent. The service plays the ringtone and the vibration. */
    internal fun ensureServiceChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = manager(context) ?: return
        val channel = NotificationChannel(
            RING_SERVICE_CHANNEL_ID,
            RING_SERVICE_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        )
        channel.description = RING_SERVICE_CHANNEL_DESCRIPTION
        channel.setSound(null, null)
        channel.enableVibration(false)
        channel.setVibrationPattern(null)
        channel.setBypassDnd(false)
        channel.lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        manager.createNotificationChannel(channel)
    }

    /**
     * Missed-call channel. CallActivityChannel.ensureCallActivityChannel must
     * match this id, name, description, and importance.
     */
    private fun ensureCallActivityChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = manager(context) ?: return
        val channel = NotificationChannel(
            CALL_ACTIVITY_CHANNEL_ID,
            CALL_ACTIVITY_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_DEFAULT,
        )
        channel.description = CALL_ACTIVITY_CHANNEL_DESCRIPTION
        manager.createNotificationChannel(channel)
    }

    private fun ringtoneUri() = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)

    private fun manager(context: Context): NotificationManager? {
        return context.applicationContext.getSystemService(NotificationManager::class.java)
    }

    private fun timeoutKey(fields: RingFields): String {
        return "${fields.baseId}/${fields.callId}"
    }

    internal fun ringNotificationId(baseId: String, callId: String): Int {
        val id = requestCode(baseId, callId, "notification")
        return if (id == 0) 1 else id
    }

    private fun missedNotificationId(baseId: String, callId: String): Int {
        return requestCode(baseId, callId, "missed_notification")
    }
}
