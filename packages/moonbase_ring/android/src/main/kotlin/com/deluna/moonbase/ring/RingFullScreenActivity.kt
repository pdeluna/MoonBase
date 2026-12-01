package com.deluna.moonbase.ring

import android.app.Activity
import android.app.KeyguardManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * The incoming-call screen. This is the only activity that shows over the
 * lock screen. It finishes when its record leaves ringing.
 */
class RingFullScreenActivity : Activity() {
    private var baseId: String = ""
    private var callId: String = ""
    private var expiresAtMs: Long = 0L
    private var callerName: String = ""
    private var listening = false

    private val recordListener = RingRecords.Listener { changedBase, changedCall ->
        if (changedBase == baseId && changedCall == callId && shouldFinish()) {
            finish()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLockScreen()
        if (!readIntent(intent)) {
            finish()
            return
        }
        if (shouldFinish()) {
            finish()
            return
        }
        setContentView(buildView())
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (!readIntent(intent) || shouldFinish()) {
            finish()
            return
        }
        setContentView(buildView())
    }

    override fun onStart() {
        super.onStart()
        if (!listening) {
            RingRecords.listen(recordListener)
            listening = true
        }
        if (baseId.isNotEmpty() && shouldFinish()) finish()
    }

    override fun onStop() {
        if (listening) {
            RingRecords.unlisten(recordListener)
            listening = false
        }
        super.onStop()
    }

    private fun onAccept() {
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard?.isKeyguardLocked == true) {
            keyguard.requestDismissKeyguard(
                this,
                object : KeyguardManager.KeyguardDismissCallback() {
                    override fun onDismissSucceeded() {
                        if (!isFinishing) openAccepted()
                    }
                },
            )
            return
        }
        if (keyguard?.isKeyguardLocked == true) return
        openAccepted()
    }

    private fun openAccepted() {
        if (shouldFinish()) {
            finish()
            return
        }
        val fields = fields()
        startActivity(acceptActivityIntent(this, fields))
        RingActions.accept(this, fields)
    }

    private fun onDecline() {
        RingActions.decline(this, fields())
        finish()
    }

    private fun shouldFinish(): Boolean {
        val record = RingRecords.get(this, baseId, callId) ?: return true
        return record.phase != PHASE_RINGING || record.expiresAtMs != expiresAtMs
    }

    private fun fields(): RingFields {
        return RingFields(baseId, callId, expiresAtMs, callerName)
    }

    private fun readIntent(intent: android.content.Intent?): Boolean {
        val fields = intent?.ringFields() ?: return false
        baseId = fields.baseId
        callId = fields.callId
        expiresAtMs = fields.expiresAtMs
        callerName = fields.callerName
        return true
    }

    private fun showOverLockScreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
    }

    private fun buildView(): LinearLayout {
        val title = intent.getStringExtra(EXTRA_TITLE) ?: ""
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(Color.WHITE)
            setPadding(dp(24), dp(72), dp(24), dp(24))
        }
        column.addView(text(title, 22f))
        column.addView(text(body, 16f))
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dp(32), 0, 0)
        }
        row.addView(button("Decline") { onDecline() })
        row.addView(button("Accept") { onAccept() })
        column.addView(row)
        return column
    }

    private fun text(value: String, sizeSp: Float): TextView {
        return TextView(this).apply {
            text = value
            textSize = sizeSp
            setTextColor(Color.BLACK)
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(0, dp(8), 0, 0)
        }
    }

    private fun button(label: String, onClick: () -> Unit): Button {
        return Button(this).apply {
            text = label
            setOnClickListener { onClick() }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                .apply { marginStart = dp(8); marginEnd = dp(8) }
        }
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }
}
