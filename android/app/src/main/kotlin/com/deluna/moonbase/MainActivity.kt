package com.deluna.moonbase

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingNotificationResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        ensureCallActivityChannel(this)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> startKeepAlive(result)
                    "stop" -> stopKeepAlive(result)
                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Activity Result API is unavailable on FlutterActivity.")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != notificationPermissionRequest) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingNotificationResult?.success(granted)
        pendingNotificationResult = null
    }

    override fun onDestroy() {
        val pending = pendingNotificationResult
        pendingNotificationResult = null
        try {
            pending?.success(false)
        } catch (_: Exception) {
            // The engine may already be gone. The Dart future must not hang.
        }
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

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33) {
            result.success(true)
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        if (pendingNotificationResult != null) {
            result.success(false)
            return
        }
        pendingNotificationResult = result
        try {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                notificationPermissionRequest,
            )
        } catch (error: Exception) {
            pendingNotificationResult = null
            result.error("notification_permission_failed", error.message, null)
        }
    }

    private companion object {
        const val channelName = "moonbase/call_keep_alive"
        const val notificationPermissionRequest = 0x4D42
    }
}
