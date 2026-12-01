package com.deluna.moonbase.ring

import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Plays one incoming ring. The notification is silent; cooldown cannot mute this
 * playback. Stopping the service never posts the missed-call notice.
 *
 * [stopSelf] runs only after [startForeground] has returned. A service started
 * with startForegroundService crashes the app on Android 12–16 if it stops
 * before that call.
 */
class RingService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var foreground = false
    private var lastStartId = 0
    private var playingToken: Int? = null
    private var playingId: Int? = null
    private var player: MediaPlayer? = null
    private var focusRequest: Any? = null
    private var legacyFocus = false
    private var deadlineRunnable: Runnable? = null

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        if (intent?.action == ACTION_STOP) {
            stopRequested(intent)
        } else {
            startRequested(intent)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        clearDeadline()
        releasePlayer()
        playingToken = null
        super.onDestroy()
    }

    private fun startRequested(intent: Intent?) {
        val record = recordFrom(intent)
        val token = intent?.getIntExtra(EXTRA_TOKEN, 0) ?: 0
        if (record == null || token == 0) {
            enterForeground(minimalNotification(), MIN_NOTIFICATION_ID)
            shutdown()
            return
        }
        val id = RingNotifier.ringNotificationId(record.baseId, record.callId)
        enterForeground(RingNotifier.serviceNotification(this, record), id)
        val current = synchronized(gate) { held }
        if (current?.token != token) {
            if (playingToken == null && current == null) shutdown()
            return
        }
        if (playingToken == token) return
        val previousId = playingId
        releasePlayer()
        playingToken = token
        playingId = id
        beginAlert()
        if (previousId != null && previousId != id) {
            getSystemService(NotificationManager::class.java)?.cancel(previousId)
        }
        armDeadline(token, record.deadlineMs)
    }

    private fun stopRequested(intent: Intent) {
        val token = intent.getIntExtra(EXTRA_TOKEN, 0)
        if (!foreground) {
            val record = recordFrom(intent)
            if (record != null) {
                enterForeground(
                    RingNotifier.serviceNotification(this, record),
                    RingNotifier.ringNotificationId(record.baseId, record.callId),
                )
            } else {
                enterForeground(minimalNotification(), MIN_NOTIFICATION_ID)
            }
        }
        val newer = synchronized(gate) {
            val current = held
            current != null && current.token != token
        }
        if (newer) return
        shutdown()
    }

    /**
     * Drops the ringtone and the notification. The ring record and the missed
     * notice stay with [RingActions.timeout].
     */
    private fun shutdown() {
        val token = playingToken
        clearDeadline()
        releasePlayer()
        playingToken = null
        playingId = null
        if (token != null) {
            synchronized(gate) { if (held?.token == token) held = null }
        }
        if (!foreground) return
        stopForeground(STOP_FOREGROUND_REMOVE)
        foreground = false
        // A newer start still in the queue has a higher id and keeps the service.
        stopSelf(lastStartId)
    }

    private fun enterForeground(notification: Notification, id: Int) {
        ServiceCompat.startForeground(
            this,
            id,
            notification,
            ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL,
        )
        foreground = true
    }

    private fun beginAlert() {
        when (alertKind()) {
            Alert.NONE -> Unit
            Alert.PULSE -> vibrate(loop = false)
            Alert.VIBRATE -> vibrate(loop = true)
            Alert.RING -> {
                requestFocus()
                if (!startRingtone()) abandonFocus()
                vibrate(loop = true)
            }
        }
    }

    private fun alertKind(): Alert {
        val notifications = getSystemService(NotificationManager::class.java)
        if (notifications != null &&
            notifications.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL
        ) {
            return Alert.NONE
        }
        val audio = getSystemService(AudioManager::class.java) ?: return Alert.NONE
        if (audio.ringerMode == AudioManager.RINGER_MODE_SILENT) return Alert.NONE
        val mode = audio.mode
        if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION) {
            return Alert.PULSE
        }
        if (audio.ringerMode == AudioManager.RINGER_MODE_VIBRATE) return Alert.VIBRATE
        return Alert.RING
    }

    private fun startRingtone(): Boolean {
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE) ?: return false
        val created = MediaPlayer()
        player = created
        return try {
            created.setAudioAttributes(ringtoneAttributes())
            created.setDataSource(this, uri)
            created.isLooping = true
            created.setOnErrorListener { mp, _, _ ->
                if (player === mp) player = null
                mp.release()
                true
            }
            created.prepare()
            created.start()
            true
        } catch (error: Exception) {
            Log.w(TAG, "ringtone failed", error)
            if (player === created) player = null
            created.release()
            false
        }
    }

    private fun requestFocus() {
        val audio = getSystemService(AudioManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(ringtoneAttributes())
                .build()
            focusRequest = request
            audio.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audio.requestAudioFocus(
                null,
                AudioManager.STREAM_RING,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
            )
            legacyFocus = true
        }
    }

    private fun abandonFocus() {
        val audio = getSystemService(AudioManager::class.java) ?: return
        val request = focusRequest
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && request is AudioFocusRequest) {
            audio.abandonAudioFocusRequest(request)
        } else if (legacyFocus) {
            @Suppress("DEPRECATION")
            audio.abandonAudioFocus(null)
        }
        focusRequest = null
        legacyFocus = false
    }

    private fun vibrate(loop: Boolean) {
        val vibrator = vibrator() ?: return
        if (!vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val effect = if (loop) {
                VibrationEffect.createWaveform(longArrayOf(0, 1000, 1000), 0)
            } else {
                VibrationEffect.createOneShot(500, VibrationEffect.DEFAULT_AMPLITUDE)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                vibrator.vibrate(
                    effect,
                    VibrationAttributes.createForUsage(VibrationAttributes.USAGE_RINGTONE),
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, ringtoneAttributes())
            }
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(
                if (loop) longArrayOf(0, 1000, 1000) else longArrayOf(0, 500),
                if (loop) 0 else -1,
            )
        }
    }

    private fun vibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Vibrator::class.java)
        }
    }

    private fun releasePlayer() {
        val current = player
        player = null
        if (current != null) {
            try {
                current.release()
            } catch (_: Exception) {
            }
        }
        abandonFocus()
        vibrator()?.cancel()
    }

    private fun armDeadline(token: Int, deadlineMs: Long) {
        clearDeadline()
        val runnable = Runnable {
            deadlineRunnable = null
            if (playingToken != token) return@Runnable
            shutdown()
        }
        deadlineRunnable = runnable
        val delay = deadlineMs - System.currentTimeMillis()
        if (delay <= 0L) {
            handler.post(runnable)
        } else {
            handler.postDelayed(runnable, delay)
        }
    }

    private fun clearDeadline() {
        deadlineRunnable?.let { handler.removeCallbacks(it) }
        deadlineRunnable = null
    }

    private fun minimalNotification(): Notification {
        RingNotifier.ensureServiceChannel(this)
        return NotificationCompat.Builder(this, RING_SERVICE_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_ring_notification)
            .setContentTitle("MoonBase")
            .build()
    }

    private fun ringtoneAttributes(): AudioAttributes {
        return AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
    }

    companion object {
        private const val TAG = "MoonBaseRing"
        private const val ACTION_START = "com.deluna.moonbase.ring.START"
        private const val ACTION_STOP = "com.deluna.moonbase.ring.STOP"
        private const val EXTRA_TOKEN = "moonbase_ring_service_token"
        private const val MIN_NOTIFICATION_ID = 1

        private val gate = Any()
        private var held: Held? = null
        private var nextToken = 0

        private data class Held(val record: RingRecord, val token: Int)

        internal fun start(context: Context, record: RingRecord): Boolean {
            val app = context.applicationContext
            val token = synchronized(gate) {
                nextToken += 1
                held = Held(record, nextToken)
                nextToken
            }
            return try {
                val component = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    app.startForegroundService(intent(app, ACTION_START, record, token))
                } else {
                    app.startService(intent(app, ACTION_START, record, token))
                }
                if (component == null) {
                    clearHeld(token)
                    false
                } else {
                    true
                }
            } catch (error: Exception) {
                clearHeld(token)
                Log.w(TAG, "startForegroundService failed", error)
                false
            }
        }

        internal fun stopIfMatch(
            context: Context,
            baseId: String,
            callId: String,
            expiresAtMs: Long,
        ): Boolean {
            val app = context.applicationContext
            val stopping = synchronized(gate) {
                val current = held ?: return false
                val record = current.record
                if (record.baseId != baseId ||
                    record.callId != callId ||
                    record.expiresAtMs != expiresAtMs
                ) {
                    return false
                }
                held = null
                current
            }
            return try {
                app.startService(intent(app, ACTION_STOP, stopping.record, stopping.token))
                true
            } catch (error: Exception) {
                synchronized(gate) { if (held == null) held = stopping }
                Log.w(TAG, "ring stop failed", error)
                false
            }
        }

        internal fun ownsNotification(baseId: String, callId: String): Boolean {
            val current = synchronized(gate) { held } ?: return false
            return current.record.baseId == baseId && current.record.callId == callId
        }

        private fun clearHeld(token: Int) {
            synchronized(gate) { if (held?.token == token) held = null }
        }

        private fun intent(context: Context, action: String, record: RingRecord, token: Int): Intent {
            return Intent(context, RingService::class.java).apply {
                this.action = action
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
                putExtra(EXTRA_TOKEN, token)
            }
        }
    }
}

private fun recordFrom(intent: Intent?): RingRecord? {
    val source = intent ?: return null
    val fields = source.ringFields() ?: return null
    return RingRecord(
        baseId = fields.baseId,
        callId = fields.callId,
        expiresAtMs = fields.expiresAtMs,
        deadlineMs = fields.deadlineMs,
        callerName = fields.callerName,
        title = source.getStringExtra(EXTRA_TITLE) ?: "",
        body = source.getStringExtra(EXTRA_BODY) ?: "",
        phase = PHASE_RINGING,
    )
}

private enum class Alert {
    NONE,
    PULSE,
    VIBRATE,
    RING,
}
