package com.deluna.moonbase.ring

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class MoonbaseRingPlugin : FlutterPlugin, ActivityAware, PluginRegistry.NewIntentListener {
    private var channel: MethodChannel? = null
    private var binding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(flutterBinding: FlutterPlugin.FlutterPluginBinding) {
        val messenger = MethodChannel(flutterBinding.binaryMessenger, CHANNEL)
        channel = messenger
        messenger.setMethodCallHandler { call, result ->
            handleCall(flutterBinding.applicationContext, call, result)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onAttachedToActivity(activityBinding: ActivityPluginBinding) {
        binding = activityBinding
        activityBinding.addOnNewIntentListener(this)
        handleLaunchIntent(activityBinding.activity, activityBinding.activity.intent)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        binding?.removeOnNewIntentListener(this)
        binding = null
    }

    override fun onReattachedToActivityForConfigChanges(activityBinding: ActivityPluginBinding) {
        onAttachedToActivity(activityBinding)
    }

    override fun onDetachedFromActivity() {
        binding?.removeOnNewIntentListener(this)
        binding = null
    }

    override fun onNewIntent(intent: Intent): Boolean {
        val activity = binding?.activity ?: return false
        handleLaunchIntent(activity, intent)
        return false
    }

    private fun handleLaunchIntent(activity: Activity, intent: Intent?) {
        if (intent == null) return
        // Recents and a relaunch of the task bring the original intent back.
        // removeExtra only edits the in-memory copy, so it does not stop that.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        when (intent.getStringExtra(EXTRA_ACTION)) {
            ACTION_ACCEPT -> {
                val fields = intent.ringFields() ?: return
                if (System.currentTimeMillis() > fields.deadlineMs + ACCEPT_REPLAY_GRACE_MS) return
                intent.removeExtra(EXTRA_ACTION)
                RingActions.accept(activity, fields)
                nudge()
            }
            ACTION_OPEN_BASE -> {
                val baseId = intent.getStringExtra(EXTRA_BASE_ID)?.takeIf { it.isNotEmpty() } ?: return
                intent.removeExtra(EXTRA_ACTION)
                RingRecords.setPendingBaseOpen(activity, baseId)
                nudge()
            }
        }
    }

    private fun nudge() {
        channel?.invokeMethod("pendingChanged", null, object : MethodChannel.Result {
            override fun success(result: Any?) {}
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
            override fun notImplemented() {}
        })
    }

    private fun handleCall(context: android.content.Context, call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "show" -> {
                    val record = ringRecord(call) ?: return result.error("bad_args", "Missing ring fields", null)
                    RingActions.show(context, record)
                    result.success(null)
                }
                "current" -> {
                    val baseId = call.argument<String>("baseId")
                    val callId = call.argument<String>("callId")
                    if (baseId.isNullOrEmpty() || callId.isNullOrEmpty()) {
                        result.success(null)
                        return
                    }
                    val record = RingRecords.get(context, baseId, callId)
                    result.success(record?.let { recordMap(it) })
                }
                "cancel" -> {
                    val fields = fields(call) ?: return result.error("bad_args", "Missing ring fields", null)
                    val reason = (call.arguments as? Map<*, *>)?.get("reason") as? String
                    RingActions.cancel(context, fields, reason)
                    result.success(null)
                }
                "showMissed" -> {
                    val baseId = call.argument<String>("baseId")
                    val callId = call.argument<String>("callId")
                    val callerName = call.argument<String>("callerName") ?: ""
                    if (baseId.isNullOrEmpty() || callId.isNullOrEmpty()) {
                        result.error("bad_args", "Missing ring fields", null)
                        return
                    }
                    RingNotifier.showMissed(context, baseId, callId, callerName)
                    result.success(null)
                }
                "readAndClearPendingAccept" -> {
                    val pending = RingRecords.readAndClearPendingAccept(context)
                    result.success(
                        pending?.let {
                            mapOf(
                                "baseId" to it.baseId,
                                "callId" to it.callId,
                                "expiresAtMs" to it.expiresAtMs,
                                "acceptedAtMs" to it.acceptedAtMs,
                            )
                        },
                    )
                }
                "readAndClearPendingBaseOpen" -> {
                    result.success(RingRecords.readAndClearPendingBaseOpen(context))
                }
                "setAppearance" -> {
                    val colors = appearance(call) ?: return result.error(
                        "bad_args",
                        "Missing appearance",
                        null,
                    )
                    RingRecords.putAppearance(context, colors.first, colors.second)
                    result.success(null)
                }
                "setAnswerWithoutUnlocking" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: return result.error(
                        "bad_args",
                        "Missing answer setting",
                        null,
                    )
                    RingRecords.putAnswerWithoutUnlocking(context, enabled)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("ring_failed", error.message, null)
        }
    }

    private fun ringRecord(call: MethodCall): RingRecord? {
        val fields = fields(call) ?: return null
        val title = call.argument<String>("title") ?: return null
        val body = call.argument<String>("body") ?: return null
        return RingRecord(
            baseId = fields.baseId,
            callId = fields.callId,
            expiresAtMs = fields.expiresAtMs,
            deadlineMs = fields.deadlineMs,
            callerName = call.argument<String>("callerName") ?: "",
            title = title,
            body = body,
            phase = PHASE_RINGING,
        )
    }

    private fun fields(call: MethodCall): RingFields? {
        val args = call.arguments as? Map<*, *> ?: return null
        val baseId = args["baseId"] as? String
        val callId = args["callId"] as? String
        val expiresAtMs = (args["expiresAtMs"] as? Number)?.toLong()
        if (baseId.isNullOrEmpty() || callId.isNullOrEmpty() || expiresAtMs == null) return null
        return RingFields(
            baseId = baseId,
            callId = callId,
            expiresAtMs = expiresAtMs,
            callerName = args["callerName"] as? String ?: "",
            deadlineMs = expiresAtMs,
        )
    }

    private fun appearance(call: MethodCall): Pair<String, RingColors>? {
        val args = call.arguments as? Map<*, *> ?: return null
        val mode = args["mode"] as? String
        if (mode != "light" && mode != "dark") return null
        fun color(key: String): Int? = (args[key] as? Number)?.toInt()
        val background = color("background") ?: return null
        val primaryText = color("primaryText") ?: return null
        val secondaryText = color("secondaryText") ?: return null
        val track = color("track") ?: return null
        val thumb = color("thumb") ?: return null
        val accept = color("accept") ?: return null
        val decline = color("decline") ?: return null
        return mode to RingColors(
            background = background,
            primaryText = primaryText,
            secondaryText = secondaryText,
            track = track,
            thumb = thumb,
            accept = accept,
            decline = decline,
        )
    }

    private fun recordMap(record: RingRecord): Map<String, Any> {
        return mapOf(
            "baseId" to record.baseId,
            "callId" to record.callId,
            "expiresAtMs" to record.expiresAtMs,
            "callerName" to record.callerName,
            "phase" to record.phase,
        )
    }

    private companion object {
        const val CHANNEL = "moonbase_ring"
        const val ACCEPT_REPLAY_GRACE_MS = 120_000L
    }
}
