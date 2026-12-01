package com.deluna.moonbase.ring

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import androidx.core.view.ViewCompat
import kotlin.math.abs

/**
 * Thumb starts in the centre. Travel either way is half the track inside the
 * thumb. Releasing past about 70% accepts to the right and declines to the
 * left. An earlier release springs back. The idle nudge is skipped when
 * animators are disabled.
 */
internal class RingAnswerSlider(
    context: Context,
    private val colors: RingColors,
    private val onAccept: () -> Unit,
    private val onDecline: () -> Unit,
) : View(context) {
    private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colors.track }
    private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colors.thumb }
    private val markPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        color = colors.secondaryText
    }

    private var fraction = 0f
    private var nudge = 0f
    private var dragging = false
    private var crossed = false
    private var nudgeAnimator: ValueAnimator? = null
    private var springAnimator: ValueAnimator? = null

    init {
        isFocusable = true
        isClickable = true
        contentDescription =
            "Incoming MoonBase call. Swipe right to accept or left to decline."
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        ViewCompat.addAccessibilityAction(this, "Accept") { _, _ ->
            onAccept()
            true
        }
        ViewCompat.addAccessibilityAction(this, "Decline") { _, _ ->
            onDecline()
            true
        }
    }

    /** Puts the thumb back in the centre. The ring itself is left alone. */
    fun springToCenter() {
        stopNudge()
        springAnimator?.cancel()
        val from = fraction
        if (from == 0f) {
            startNudge()
            return
        }
        if (!ValueAnimator.areAnimatorsEnabled()) {
            fraction = 0f
            invalidate()
            return
        }
        springAnimator = ValueAnimator.ofFloat(from, 0f).apply {
            duration = 200
            addUpdateListener {
                fraction = it.animatedValue as Float
                invalidate()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (springAnimator !== animation) return
                    springAnimator = null
                    fraction = 0f
                    if (!dragging) startNudge()
                }
            })
            start()
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        startNudge()
    }

    override fun onDetachedFromWindow() {
        stopNudge()
        springAnimator?.cancel()
        springAnimator = null
        super.onDetachedFromWindow()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(88))
    }

    override fun onDraw(canvas: Canvas) {
        val geom = geom()
        val x = geom.center + fraction * geom.travel +
            if (fraction == 0f && !dragging) nudge else 0f
        val top = geom.cy - geom.thumb
        val bottom = geom.cy + geom.thumb
        canvas.drawRoundRect(
            geom.trackLeft,
            top,
            geom.trackRight,
            bottom,
            geom.thumb,
            geom.thumb,
            trackPaint,
        )
        if (fraction != 0f) {
            fillPaint.color = if (fraction > 0f) colors.accept else colors.decline
            canvas.drawRoundRect(
                minOf(geom.center, x),
                top,
                maxOf(geom.center, x),
                bottom,
                geom.thumb,
                geom.thumb,
                fillPaint,
            )
        }
        markPaint.textSize = geom.thumb
        val markY = geom.cy + geom.thumb * 0.35f
        canvas.drawText("✕", geom.trackLeft + geom.thumb, markY, markPaint)
        canvas.drawText("✓", geom.trackRight - geom.thumb, markY, markPaint)
        canvas.drawCircle(x, geom.cy, geom.thumb, thumbPaint)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                dragging = true
                crossed = false
                stopNudge()
                springAnimator?.cancel()
                springAnimator = null
                moveTo(event.x)
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                if (!dragging) return false
                moveTo(event.x)
                return true
            }
            MotionEvent.ACTION_UP -> {
                if (!dragging) return false
                dragging = false
                parent?.requestDisallowInterceptTouchEvent(false)
                when {
                    fraction >= THRESHOLD -> onAccept()
                    fraction <= -THRESHOLD -> onDecline()
                    else -> springToCenter()
                }
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                if (!dragging) return false
                dragging = false
                parent?.requestDisallowInterceptTouchEvent(false)
                springToCenter()
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    private fun moveTo(x: Float) {
        val geom = geom()
        if (geom.travel <= 0f) return
        fraction = ((x - geom.center) / geom.travel).coerceIn(-1f, 1f)
        if (!crossed && abs(fraction) >= THRESHOLD) {
            crossed = true
            performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        }
        invalidate()
    }

    private fun startNudge() {
        if (!ValueAnimator.areAnimatorsEnabled()) return
        if (dragging || fraction != 0f || !isAttachedToWindow || nudgeAnimator != null) return
        val reach = dp(8).toFloat()
        nudgeAnimator = ValueAnimator.ofFloat(-reach, reach).apply {
            duration = 500
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            addUpdateListener {
                nudge = it.animatedValue as Float
                invalidate()
            }
            start()
        }
    }

    private fun stopNudge() {
        nudgeAnimator?.cancel()
        nudgeAnimator = null
        nudge = 0f
    }

    private fun geom(): Geom {
        val thumb = dp(28).toFloat()
        val trackLeft = paddingLeft.toFloat()
        val trackRight = (width - paddingRight).toFloat()
        return Geom(
            trackLeft = trackLeft,
            trackRight = trackRight,
            center = (trackLeft + trackRight) / 2f,
            travel = ((trackRight - trackLeft) / 2f - thumb).coerceAtLeast(0f),
            thumb = thumb,
            cy = height / 2f,
        )
    }

    private fun dp(value: Int): Int {
        return (value * resources.displayMetrics.density).toInt()
    }

    private data class Geom(
        val trackLeft: Float,
        val trackRight: Float,
        val center: Float,
        val travel: Float,
        val thumb: Float,
        val cy: Float,
    )

    private companion object {
        const val THRESHOLD = 0.7f
    }
}
