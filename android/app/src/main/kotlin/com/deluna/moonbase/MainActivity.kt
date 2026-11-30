package com.deluna.moonbase

import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        ensureCallActivityChannel(this)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, keepAliveChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> startKeepAlive(result)
                    "stop" -> stopKeepAlive(result)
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

    private companion object {
        const val keepAliveChannelName = "moonbase/call_keep_alive"
        const val deviceChannelName = "moonbase/device"
    }
}
