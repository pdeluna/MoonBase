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
        val text = intent?.getStringExtra(extraText) ?: "Sharing live location"
        try {
            ServiceCompat.startForeground(
                this,
                notificationId,
                buildNotification(text),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
            )
        } catch (error: Exception) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    private fun buildNotification(text: String): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                channelId,
                channelName,
                NotificationManager.IMPORTANCE_LOW,
            )
            channel.description = channelDescription
            manager.createNotificationChannel(channel)
        }
        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, LiveLocationService::class.java).setAction(actionStop),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, channelId)
            .setSmallIcon(R.drawable.ic_live_location)
            .setContentTitle(text)
            .setContentText(text)
            .setOngoing(true)
            .addAction(0, "Stop", stop)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }

    companion object {
        const val notificationId = 257
        const val channelId = "moonbase_live_location"
        const val channelName = "Live location"
        const val channelDescription = "Shown while live location is on."
        const val extraText = "text"
        const val actionStop = "com.deluna.moonbase.action.STOP_LIVE_LOCATION"
    }
}
