package com.deluna.moonbase

import android.Manifest
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        ensureCallActivityChannel(this)
        ensureChatMessagesChannel(this)
        ensureLocationRequestsChannel(this)
        super.onCreate(savedInstanceState)
        deliverOpenLocation(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        deliverOpenLocation(intent)
    }

    private fun deliverOpenLocation(intent: Intent?) {
        if (intent?.getBooleanExtra(LiveLocationService.extraOpenLocation, false) != true) {
            return
        }
        intent.removeExtra(LiveLocationService.extraOpenLocation)
        LiveLocationBridge.openLocation()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        registerChatNotificationsChannel(messenger, this)
        MethodChannel(messenger, keepAliveChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> startKeepAlive(result)
                    "stop" -> stopKeepAlive(result)
                    else -> result.notImplemented()
                }
            }
        val liveLocation = MethodChannel(messenger, liveLocationChannelName)
        LiveLocationBridge.channel = liveLocation
        liveLocation.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> startLiveLocation(
                    call.argument<String>("title"),
                    call.argument<String>("body"),
                    result,
                )
                "stop" -> stopLiveLocation(result)
                "stopped" -> {
                    val title = call.argument<String>("title")
                    val body = call.argument<String>("body")
                    if (title.isNullOrEmpty() || body.isNullOrEmpty()) {
                        result.error("stopped_failed", "Missing notification text", null)
                    } else {
                        LiveLocationService.showStopped(this, title, body)
                        result.success(null)
                    }
                }
                "consumeOpenLocation" -> {
                    val open = LiveLocationBridge.pendingOpenLocation
                    LiveLocationBridge.pendingOpenLocation = false
                    result.success(open)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, deviceChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "androidSdkInt" -> result.success(Build.VERSION.SDK_INT)
                    else -> result.notImplemented()
                }
            }
        MethodChannel(messenger, callSoundsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> playCallSound(call.argument<String>("id"), result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        // Android 11 and older finish the root activity on back, which kills
        // the engine before Dart can send stop. The notification must not
        // outlive the call.
        if (isFinishing) {
            try {
                stopService(Intent(this, CallKeepAliveService::class.java))
            } catch (_: Exception) {
            }
        }
        super.onDestroy()
    }

    private fun playCallSound(id: String?, result: MethodChannel.Result) {
        if (id.isNullOrEmpty()) {
            result.error("play_failed", "Missing call sound id", null)
            return
        }
        try {
            playCallChime(id)
            result.success(null)
        } catch (error: Exception) {
            result.error("play_failed", error.message, null)
        }
    }

    private fun startKeepAlive(result: MethodChannel.Result) {
        try {
            ContextCompat.startForegroundService(
                this,
                Intent(this, CallKeepAliveService::class.java),
            )
            result.success(null)
        } catch (error: Exception) {
            result.error("start_failed", error.message, null)
        }
    }

    private fun stopKeepAlive(result: MethodChannel.Result) {
        try {
            stopService(Intent(this, CallKeepAliveService::class.java))
            result.success(null)
        } catch (error: Exception) {
            result.error("stop_failed", error.message, null)
        }
    }

    private fun startLiveLocation(
        title: String?,
        body: String?,
        result: MethodChannel.Result,
    ) {
        if (title.isNullOrEmpty() || body.isNullOrEmpty()) {
            result.error("start_failed", "Missing notification text", null)
            return
        }
        try {
            ContextCompat.startForegroundService(
                this,
                Intent(this, LiveLocationService::class.java)
                    .putExtra(LiveLocationService.extraTitle, title)
                    .putExtra(LiveLocationService.extraBody, body),
            )
            if (liveNotificationsBlocked()) {
                LiveLocationBridge.notificationsBlocked()
            }
            result.success(null)
        } catch (error: Exception) {
            result.error("start_failed", error.message, null)
        }
    }

    private fun liveNotificationsBlocked(): Boolean {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager != null && !manager.areNotificationsEnabled()) return true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        }
        return false
    }

    private fun stopLiveLocation(result: MethodChannel.Result) {
        try {
            stopService(Intent(this, LiveLocationService::class.java))
            result.success(null)
        } catch (error: Exception) {
            result.error("stop_failed", error.message, null)
        }
    }

    private companion object {
        const val keepAliveChannelName = "moonbase/call_keep_alive"
        const val liveLocationChannelName = "moonbase/live_location"
        const val deviceChannelName = "moonbase/device"
        const val callSoundsChannelName = "moonbase/call_sounds"
    }
}
