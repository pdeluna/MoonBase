package com.deluna.moonbase.ring

import android.animation.ValueAnimator
import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.view.WindowInsetsControllerCompat

/**
 * The incoming-call screen. This is the only activity that shows over the
 * lock screen. It finishes when its record leaves ringing.
 *
 * A cancelled or failed keyguard dismiss springs the moon back and leaves
 * the record ringing, so the screen stays up. An auto-accept from the
 * notification with no moon finishes instead, and the ring continues in
 * the shade.
 */
class RingFullScreenActivity : Activity() {
    private var baseId: String = ""
    private var callId: String = ""
    private var expiresAtMs: Long = 0L
    private var deadlineMs: Long = 0L
    private var callerName: String = ""
    private var listening = false
    private var dismissingKeyguard = false
    private var autoAcceptMode = false
    private var moon: RingMoonControl? = null
    private var screenFade: ValueAnimator? = null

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
        if (takeAutoAccept(intent)) {
            autoAcceptMode = true
            onAccept()
            return
        }
        setContentView(buildView())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        dismissingKeyguard = false
        autoAcceptMode = false
        screenFade?.cancel()
        window.decorView.alpha = 1f
        if (!readIntent(intent) || shouldFinish()) {
            finish()
            return
        }
        if (takeAutoAccept(intent)) {
            autoAcceptMode = true
            onAccept()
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

    override fun onDestroy() {
        screenFade?.cancel()
        screenFade = null
        super.onDestroy()
    }

    private fun onAccept() {
        if (dismissingKeyguard) return
        val keyguard = getSystemService(KeyguardManager::class.java)
        val locked = keyguard?.isKeyguardLocked == true
        if (locked &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1 &&
            RingRecords.answerWithoutUnlocking(this)
        ) {
            openAccepted(lockedCall = true)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && locked) {
            dismissingKeyguard = true
            keyguard.requestDismissKeyguard(
                this,
                object : KeyguardManager.KeyguardDismissCallback() {
                    override fun onDismissSucceeded() {
                        dismissingKeyguard = false
                        if (!isFinishing) openAccepted()
                    }

                    override fun onDismissCancelled() {
                        springBack()
                    }

                    override fun onDismissError() {
                        springBack()
                    }
                },
            )
            return
        }
        if (locked) {
            springBack()
            return
        }
        openAccepted()
    }

    private fun springBack() {
        dismissingKeyguard = false
        if (isFinishing || isDestroyed) return
        if (autoAcceptMode) {
            finish()
            return
        }
        fadeScreen(1f)
        moon?.springToCenter()
    }

    /** Matches the moon's flight, so the screen is gone when the call opens. */
    private fun fadeScreen(to: Float) {
        if (isDestroyed) return
        val view = window.decorView
        screenFade?.cancel()
        if (!ValueAnimator.areAnimatorsEnabled()) {
            view.alpha = to
            return
        }
        screenFade = ValueAnimator.ofFloat(view.alpha, to).apply {
            duration = SCREEN_FADE_MS
            addUpdateListener { view.alpha = it.animatedValue as Float }
            start()
        }
    }

    private fun openAccepted(lockedCall: Boolean = false) {
        if (shouldFinish()) {
            finish()
            return
        }
        val fields = fields()
        startActivity(acceptActivityIntent(this, fields, lockedCall = lockedCall))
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
        return RingFields(baseId, callId, expiresAtMs, callerName, deadlineMs)
    }

    private fun readIntent(intent: Intent?): Boolean {
        val fields = intent?.ringFields() ?: return false
        baseId = fields.baseId
        callId = fields.callId
        expiresAtMs = fields.expiresAtMs
        deadlineMs = fields.deadlineMs
        callerName = fields.callerName
        return true
    }

    /**
     * True when this launch should answer immediately. Ignores a history
     * relaunch and an Accept older than the replay window.
     */
    private fun takeAutoAccept(intent: Intent?): Boolean {
        if (intent == null || !intent.getBooleanExtra(EXTRA_AUTO_ACCEPT, false)) return false
        intent.removeExtra(EXTRA_AUTO_ACCEPT)
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        if (System.currentTimeMillis() > deadlineMs + ACCEPT_REPLAY_GRACE_MS) return false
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
        val colors = RingRecords.appearance(this)
        window.decorView.setBackgroundColor(colors.background)
        @Suppress("DEPRECATION")
        window.statusBarColor = colors.background
        WindowInsetsControllerCompat(window, window.decorView).isAppearanceLightStatusBars =
            isLight(colors.background)

        val record = RingRecords.get(this, baseId, callId)
        val caller = callerName.ifBlank { record?.callerName ?: "" }.ifBlank { "MoonBase" }
        val baseName = (intent.getStringExtra(EXTRA_BODY) ?: record?.body ?: "").ifBlank { "MoonBase" }

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(colors.background)
            clipChildren = false
            setPadding(dp(24), dp(72), dp(24), dp(32))
        }
        column.addView(avatar(record, colors))
        column.addView(label(caller, 32f, colors.primaryText, bold = true))
        column.addView(label(baseName, 20f, colors.secondaryText, bold = false))
        column.addView(label("MoonBase call", 14f, colors.secondaryText, bold = false))
        val answer = RingMoonControl(
            this,
            colors,
            onAccept = { onAccept() },
            onDecline = { onDecline() },
            onFadeOut = { fadeScreen(0f) },
        )
        moon = answer
        column.addView(
            answer,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ),
        )
        return column
    }

    private fun avatar(record: RingRecord?, colors: RingColors): ImageView {
        return ImageView(this).apply {
            val bitmap = record?.let { RingAvatar.load(this@RingFullScreenActivity, it) }
            if (bitmap != null) {
                setImageBitmap(bitmap)
            } else {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(colors.thumb)
                }
            }
            layoutParams = LinearLayout.LayoutParams(dp(112), dp(112)).apply {
                bottomMargin = dp(24)
            }
        }
    }

    private fun label(value: String, sizeSp: Float, color: Int, bold: Boolean): TextView {
        return TextView(this).apply {
            text = value
            textSize = sizeSp
            setTextColor(color)
            gravity = Gravity.CENTER_HORIZONTAL
            if (bold) setTypeface(typeface, Typeface.BOLD)
            setPadding(dp(8), dp(4), dp(8), dp(4))
        }
    }

    private fun isLight(color: Int): Boolean {
        val red = Color.red(color) / 255.0
        val green = Color.green(color) / 255.0
        val blue = Color.blue(color) / 255.0
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.5
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }

    private companion object {
        const val SCREEN_FADE_MS = 320L
        const val ACCEPT_REPLAY_GRACE_MS = 120_000L
    }
}
