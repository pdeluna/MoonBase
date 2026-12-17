package com.deluna.moonbase

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/** Location foreground service shown while live sharing is on. */
class LiveLocationService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == actionStop) {
            LiveLocationBridge.requestStop()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        val title = intent?.getStringExtra(extraTitle) ?: "Sharing live location"
        val body = intent?.getStringExtra(extraBody) ?: title
        try {
            ServiceCompat.startForeground(
                this,
                notificationId,
                buildNotification(title, body),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
            )
        } catch (error: Exception) {
            LiveLocationBridge.startFailed()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    private fun buildNotification(title: String, body: String): Notification {
        ensureChannel(this)
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, LiveLocationService::class.java).setAction(actionStop),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, channelId)
            .setSmallIcon(R.drawable.ic_live_location)
            .setContentTitle(title)
            .setContentText(body)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(openLocationIntent(this, 3))
            .addAction(0, "Stop", stop)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
    }

    companion object {
        const val notificationId = 257
        const val channelId = "moonbase_live_location_v2"
        const val legacyChannelId = "moonbase_live_location"
        const val channelName = "Live location"
        const val channelDescription = "Shown while live location is on."
        const val extraTitle = "title"
        const val extraBody = "body"
        const val extraOpenLocation = "open_location"
        const val stoppedNotificationId = 258
        const val actionStop = "com.deluna.moonbase.action.STOP_LIVE_LOCATION"
        const val actionOpenLocation = "com.deluna.moonbase.action.OPEN_LIVE_LOCATION"

        fun ensureChannel(context: android.content.Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.deleteNotificationChannel(legacyChannelId)
            val channel = NotificationChannel(
                channelId,
                channelName,
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            channel.description = channelDescription
            channel.setSound(null, null)
            channel.enableVibration(false)
            manager.createNotificationChannel(channel)
        }

        fun openLocationIntent(
            context: android.content.Context,
            requestCode: Int,
        ): PendingIntent = PendingIntent.getActivity(
            context,
            requestCode,
            Intent(context, MainActivity::class.java)
                .setAction(actionOpenLocation)
                .putExtra(extraOpenLocation, true)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        fun showStopped(context: android.content.Context, title: String, body: String) {
            ensureChannel(context)
            val manager = context.getSystemService(NotificationManager::class.java)
            val open = openLocationIntent(context, 2)
            val notification = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.ic_live_location)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .setSilent(true)
                .setContentIntent(open)
                .build()
            manager.notify(stoppedNotificationId, notification)
        }
    }
}
