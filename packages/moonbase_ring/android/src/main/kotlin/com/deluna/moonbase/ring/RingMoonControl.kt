package com.deluna.moonbase.ring

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.VelocityTracker
import android.view.View
import android.view.ViewConfiguration
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.OvershootInterpolator
import androidx.core.view.ViewCompat
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.sin

/**
 * The moon sits in the centre of a faint orbit. A drag starts on the moon and
 * follows the finger from there, with resistance, growing as it approaches
 * the ring. Releasing downward declines; any other direction that clears the
 * ring, or a fling with some travel, answers. A tap springs home.
 *
 * The logo bitmap is cached for the process. A launcher-icon fallback belongs
 * to this view and is recycled with it.
 */
internal class RingMoonControl(
    context: Context,
    private val colors: RingColors,
    private val onAccept: () -> Unit,
    private val onDecline: () -> Unit,
    private val onFadeOut: () -> Unit,
) : View(context) {
    private val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.BUTT
    }
    private val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        color = colors.secondaryText
    }
    private val moonPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fallbackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colors.thumb }
    private val arcRect = RectF()
    private val shaderMatrix = Matrix()
    private val overshoot = OvershootInterpolator(OVERSHOOT)
    private val decelerate = DecelerateInterpolator()

    private val moonImage = MoonImages.acquire(context)
    private var moonShader: BitmapShader? = null
    private var shaderBitmap: Bitmap? = null

    private var offsetX = 0f
    private var offsetY = 0f
    private var driftX = 0f
    private var driftY = 0f
    private var moonAlpha = 1f
    private var scale = 1f
    private var dragging = false
    private var settled = false
    private var crossed = false
    private var activePointer = MotionEvent.INVALID_POINTER_ID
    private var downX = 0f
    private var downY = 0f
    private var startOffsetX = 0f
    private var startOffsetY = 0f
    private var velocityTracker: VelocityTracker? = null
    private var motion: ValueAnimator? = null
    private var motionToken = 0
    private var drift: ValueAnimator? = null

    init {
        isFocusable = true
        isClickable = true
        contentDescription = "Drag the moon out of its orbit to answer, or down to decline"
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        ViewCompat.addAccessibilityAction(this, "Accept") { _, _ ->
            if (!settled) {
                abandonGesture()
                confirmCommit()
                onAccept()
            }
            true
        }
        ViewCompat.addAccessibilityAction(this, "Decline") { _, _ ->
            if (!settled) {
                abandonGesture()
                confirmCommit()
                onDecline()
            }
            true
        }
    }

    /** Puts the moon back in the centre. The ring itself is left alone. */
    fun springToCenter() {
        dragging = false
        settled = false
        crossed = false
        activePointer = MotionEvent.INVALID_POINTER_ID
        parent?.requestDisallowInterceptTouchEvent(false)
        recycleTracker()
        stopDrift()
        val fromX = offsetX
        val fromY = offsetY
        val fromAlpha = moonAlpha
        val radius = orbitRadius()
        val far = hypot(fromX, fromY) > radius || fromAlpha < 0.99f
        val token = beginMotion()
        if (fromX == 0f && fromY == 0f && fromAlpha >= 0.99f) {
            scale = 1f
            moonAlpha = 1f
            invalidate()
            startDrift()
            return
        }
        if (!ValueAnimator.areAnimatorsEnabled()) {
            offsetX = 0f
            offsetY = 0f
            moonAlpha = 1f
            scale = 1f
            invalidate()
            return
        }
        motion = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = SPRING_MS
            addUpdateListener {
                var t = overshoot.getInterpolation(it.animatedFraction)
                if (far) t = t.coerceAtMost(1f)
                offsetX = fromX * (1f - t)
                offsetY = fromY * (1f - t)
                moonAlpha = fromAlpha + (1f - fromAlpha) * t.coerceIn(0f, 1f)
                scale = moonScale(hypot(offsetX, offsetY), radius)
                invalidate()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (token != motionToken || motion !== animation) return
                    motion = null
                    offsetX = 0f
                    offsetY = 0f
                    moonAlpha = 1f
                    scale = 1f
                    invalidate()
                    if (!dragging && !settled && isAttachedToWindow) startDrift()
                }
            })
            start()
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        startDrift()
    }

    override fun onDetachedFromWindow() {
        beginMotion()
        stopDrift()
        recycleTracker()
        moonImage.release()
        super.onDetachedFromWindow()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(
            MeasureSpec.getSize(widthMeasureSpec),
            MeasureSpec.getSize(heightMeasureSpec),
        )
    }

    override fun onDraw(canvas: Canvas) {
        val cx = centerX()
        val cy = centerY()
        val radius = orbitRadius()
        if (radius <= 0f) return
        arcPaint.strokeWidth = dp(STROKE_DP)
        arcRect.set(cx - radius, cy - radius, cx + radius, cy + radius)
        val drawn = hypot(offsetX, offsetY)
        val approach = if (dragging) (drawn / radius).coerceIn(0f, 1f) else 0f
        val headingDown = dragging && isDecline(offsetX, offsetY)
        arcPaint.color = tint(
            colors.decline,
            if (headingDown) ARC_ALPHA + (1f - ARC_ALPHA) * approach else ARC_ALPHA,
        )
        canvas.drawArc(arcRect, DECLINE_START, DECLINE_SWEEP, false, arcPaint)
        arcPaint.color = tint(
            colors.accept,
            if (dragging && !headingDown && drawn > 0f) {
                ARC_ALPHA + (1f - ARC_ALPHA) * approach
            } else {
                ARC_ALPHA
            },
        )
        canvas.drawArc(arcRect, ACCEPT_START, ACCEPT_SWEEP, false, arcPaint)

        labelPaint.textSize = sp(LABEL_SP)
        val gap = dp(LABEL_GAP_DP)
        canvas.drawText("Answer", cx, cy - radius - gap, labelPaint)
        canvas.drawText("Decline", cx, cy + radius + gap - labelPaint.ascent(), labelPaint)

        val idle = !dragging && motion == null && !settled
        val moonRadius = moonRadius() * scale
        drawMoon(
            canvas,
            cx + offsetX + if (idle) driftX else 0f,
            cy + offsetY + if (idle) driftY else 0f,
            moonRadius,
        )
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                if (settled || dragging) return true
                if (!grabbedMoon(event.x, event.y)) return false
                parent?.requestDisallowInterceptTouchEvent(true)
                val drifting = motion == null && !settled
                startOffsetX = offsetX + if (drifting) driftX else 0f
                startOffsetY = offsetY + if (drifting) driftY else 0f
                offsetX = startOffsetX
                offsetY = startOffsetY
                activePointer = event.getPointerId(0)
                dragging = true
                crossed = false
                moonAlpha = 1f
                downX = event.x
                downY = event.y
                stopDrift()
                beginMotion()
                track(event)
                moveTo(event.x, event.y)
                return true
            }
            MotionEvent.ACTION_POINTER_DOWN -> return true
            MotionEvent.ACTION_MOVE -> {
                if (!dragging) return true
                val index = event.findPointerIndex(activePointer)
                if (index < 0) return true
                track(event)
                moveTo(event.getX(index), event.getY(index))
                return true
            }
            MotionEvent.ACTION_POINTER_UP -> {
                val id = event.getPointerId(event.actionIndex)
                if (id != activePointer || !dragging) return true
                finishDrag(event)
                return true
            }
            MotionEvent.ACTION_UP -> {
                if (!dragging) return true
                finishDrag(event)
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                if (!dragging) return true
                dragging = false
                activePointer = MotionEvent.INVALID_POINTER_ID
                parent?.requestDisallowInterceptTouchEvent(false)
                recycleTracker()
                springToCenter()
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    private fun finishDrag(event: MotionEvent) {
        val index = event.findPointerIndex(activePointer).let { if (it < 0) 0 else it }
        val x = event.getX(index)
        val y = event.getY(index)
        track(event)
        val tracker = velocityTracker
        tracker?.computeCurrentVelocity(1000)
        val vx = tracker?.getXVelocity(activePointer) ?: 0f
        val vy = tracker?.getYVelocity(activePointer) ?: 0f
        moveTo(x, y)
        dragging = false
        activePointer = MotionEvent.INVALID_POINTER_ID
        parent?.requestDisallowInterceptTouchEvent(false)
        recycleTracker()
        release(vx, vy, x, y)
    }

    private fun release(vx: Float, vy: Float, x: Float, y: Float) {
        val radius = orbitRadius()
        if (radius <= 0f) {
            springToCenter()
            return
        }
        val drawn = hypot(offsetX, offsetY)
        val travel = hypot(x - downX, y - downY)
        if (travel < touchSlop()) {
            springToCenter()
            return
        }
        val speed = hypot(vx, vy)
        val fling = speed >= dp(FLING_DP_PER_S) &&
            (drawn >= FLING_MIN_DRAWN * radius || travel >= dp(FLING_MIN_TRAVEL_DP))
        if (!fling && drawn < radius) {
            springToCenter()
            return
        }
        val dx = if (fling) vx else offsetX
        val dy = if (fling) vy else offsetY
        if (isDecline(dx, dy)) drop(fling, vy.coerceAtLeast(0f)) else fly(dx, dy, fling, speed)
    }

    private fun fly(dx: Float, dy: Float, fling: Boolean, speed: Float) {
        val length = hypot(dx, dy)
        if (length <= 0f) {
            springToCenter()
            return
        }
        confirmCommit()
        if (!ValueAnimator.areAnimatorsEnabled()) {
            onAccept()
            return
        }
        settled = true
        stopDrift()
        val token = beginMotion()
        onFadeOut()
        val stepX = dx / length
        val stepY = dy / length
        val fromX = offsetX
        val fromY = offsetY
        val distance = hypot(width.toFloat(), height.toFloat()).coerceAtLeast(dp(DROP_DP))
        val radius = orbitRadius()
        motion = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = throwDuration(distance, speed, fling)
            interpolator = decelerate
            addUpdateListener {
                val t = it.animatedValue as Float
                offsetX = fromX + stepX * distance * t
                offsetY = fromY + stepY * distance * t
                moonAlpha = 1f - t
                scale = moonScale(hypot(offsetX, offsetY), radius)
                invalidate()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (token != motionToken || motion !== animation) return
                    motion = null
                    if (!isAttachedToWindow) return
                    onAccept()
                }
            })
            start()
        }
    }

    private fun drop(fling: Boolean, downwardSpeed: Float) {
        confirmCommit()
        if (!ValueAnimator.areAnimatorsEnabled()) {
            onDecline()
            return
        }
        settled = true
        stopDrift()
        val token = beginMotion()
        val fromY = offsetY
        val distance = dp(DROP_DP)
        motion = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = throwDuration(distance, downwardSpeed, fling)
            interpolator = decelerate
            addUpdateListener {
                val t = it.animatedValue as Float
                offsetY = fromY + distance * t
                moonAlpha = 1f - t
                invalidate()
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (token != motionToken || motion !== animation) return
                    motion = null
                    if (!isAttachedToWindow) return
                    onDecline()
                }
            })
            start()
        }
    }

    private fun grabbedMoon(x: Float, y: Float): Boolean {
        val drifting = motion == null && !settled && !dragging
        val moonX = centerX() + offsetX + if (drifting) driftX else 0f
        val moonY = centerY() + offsetY + if (drifting) driftY else 0f
        val reach = moonRadius() * scale + dp(16f)
        return hypot(x - moonX, y - moonY) <= reach
    }

    private fun moveTo(x: Float, y: Float) {
        val radius = orbitRadius()
        val dx = startOffsetX + (x - downX)
        val dy = startOffsetY + (y - downY)
        val distance = hypot(dx, dy)
        val drawn = resist(distance, radius)
        if (distance > 0f) {
            offsetX = dx / distance * drawn
            offsetY = dy / distance * drawn
        } else {
            offsetX = 0f
            offsetY = 0f
        }
        scale = moonScale(drawn, radius)
        if (!crossed && radius > 0f && drawn >= radius) {
            crossed = true
            performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        }
        invalidate()
    }

    private fun abandonGesture() {
        dragging = false
        crossed = false
        activePointer = MotionEvent.INVALID_POINTER_ID
        parent?.requestDisallowInterceptTouchEvent(false)
        recycleTracker()
        stopDrift()
        beginMotion()
    }

    private fun beginMotion(): Int {
        motionToken += 1
        motion?.cancel()
        motion = null
        return motionToken
    }

    private fun startDrift() {
        if (!ValueAnimator.areAnimatorsEnabled()) return
        if (dragging || settled || motion != null || !isAttachedToWindow || drift != null) return
        if (offsetX != 0f || offsetY != 0f) return
        val reach = dp(DRIFT_DP)
        drift = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = DRIFT_MS
            repeatCount = ValueAnimator.INFINITE
            interpolator = LinearInterpolator()
            addUpdateListener {
                val angle = (2.0 * PI * it.animatedFraction).toFloat()
                driftX = cos(angle) * reach
                driftY = sin(angle) * reach
                invalidate()
            }
            start()
        }
    }

    private fun stopDrift() {
        drift?.cancel()
        drift = null
        driftX = 0f
        driftY = 0f
    }

    private fun track(event: MotionEvent) {
        if (velocityTracker == null) velocityTracker = VelocityTracker.obtain()
        velocityTracker?.addMovement(event)
    }

    private fun recycleTracker() {
        velocityTracker?.recycle()
        velocityTracker = null
    }

    private fun drawMoon(canvas: Canvas, cx: Float, cy: Float, radius: Float) {
        if (radius <= 0f) return
        val bitmap = moonImage.bitmap
        if (bitmap == null || bitmap.isRecycled) {
            canvas.drawCircle(cx, cy, radius, fallbackPaint)
            return
        }
        val shader = shaderFor(bitmap)
        val fit = maxOf(
            radius * 2f / bitmap.width.coerceAtLeast(1),
            radius * 2f / bitmap.height.coerceAtLeast(1),
        )
        shaderMatrix.setScale(fit, fit)
        shaderMatrix.postTranslate(cx - bitmap.width * fit / 2f, cy - bitmap.height * fit / 2f)
        shader.setLocalMatrix(shaderMatrix)
        moonPaint.shader = shader
        moonPaint.alpha = (moonAlpha * 255f).toInt().coerceIn(0, 255)
        canvas.drawCircle(cx, cy, radius, moonPaint)
    }

    private fun shaderFor(bitmap: Bitmap): BitmapShader {
        val current = moonShader
        if (current != null && shaderBitmap === bitmap) return current
        val created = BitmapShader(bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        shaderBitmap = bitmap
        moonShader = created
        return created
    }

    private fun centerX(): Float = width / 2f

    /** Drops the whole orbit toward the thumb, keeping the labels on screen. */
    private fun centerY(): Float {
        val clearance = orbitRadius() + dp(LABEL_GAP_DP) + sp(LABEL_SP)
        val low = clearance
        val high = (height - clearance).coerceAtLeast(low)
        return (height / 2f + dp(ORBIT_LOWER_DP)).coerceIn(low, high)
    }

    private fun orbitRadius(): Float {
        val stroke = dp(STROKE_DP)
        val inset = dp(INSET_DP) + stroke / 2f
        val limit = min(width, height) / 2f - inset
        return min(dp(RING_DP), limit).coerceAtLeast(0f)
    }

    private fun moonRadius(): Float {
        val limit = min(width, height) / 2f - dp(4f)
        return min(dp(MOON_DP) / 2f, limit).coerceAtLeast(0f)
    }

    private fun moonScale(drawn: Float, radius: Float): Float {
        if (!ValueAnimator.areAnimatorsEnabled() || radius <= 0f) return 1f
        return 1f + 0.4f * (drawn / radius).coerceAtMost(1f)
    }

    private fun throwDuration(distance: Float, speed: Float, fling: Boolean): Long {
        if (!fling) return 300L
        if (speed <= 0f) return 350L
        return (distance / speed * 1000f).toLong().coerceIn(180L, 350L)
    }

    private fun confirmCommit() {
        val kind = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            HapticFeedbackConstants.CONFIRM
        } else {
            HapticFeedbackConstants.VIRTUAL_KEY
        }
        performHapticFeedback(kind)
    }

    private fun touchSlop(): Float {
        return ViewConfiguration.get(context).scaledTouchSlop.toFloat()
    }

    private fun resist(distance: Float, radius: Float): Float {
        if (radius <= 0f) return distance
        return if (distance <= radius) {
            distance * (1f - 0.28f * distance / radius)
        } else {
            0.72f * radius + (distance - radius) * 0.55f
        }
    }

    private fun isDecline(dx: Float, dy: Float): Boolean {
        if (dx == 0f && dy == 0f) return false
        val angle = atan2(dy.toDouble(), dx.toDouble())
        var delta = abs(angle - PI / 2.0) % (2.0 * PI)
        if (delta > PI) delta = 2.0 * PI - delta
        return delta <= PI / 3.0
    }

    private fun tint(color: Int, alpha: Float): Int {
        val applied = (Color.alpha(color) * alpha).toInt().coerceIn(0, 255)
        return Color.argb(applied, Color.red(color), Color.green(color), Color.blue(color))
    }

    private fun dp(value: Float): Float {
        return value * resources.displayMetrics.density
    }

    private fun sp(value: Float): Float {
        return android.util.TypedValue.applyDimension(
            android.util.TypedValue.COMPLEX_UNIT_SP,
            value,
            resources.displayMetrics,
        )
    }

    private companion object {
        const val ORBIT_LOWER_DP = 144f
        const val MOON_DP = 88f
        const val RING_DP = 84f
        const val INSET_DP = 12f
        const val STROKE_DP = 3f
        const val LABEL_SP = 14f
        const val LABEL_GAP_DP = 16f
        const val DRIFT_DP = 6f
        const val DRIFT_MS = 3200L
        const val FLING_DP_PER_S = 900f
        const val FLING_MIN_DRAWN = 0.35f
        const val FLING_MIN_TRAVEL_DP = 24f
        const val DROP_DP = 160f
        const val FLY_MS = 320L
        const val DROP_MS = 280L
        const val SPRING_MS = 380L
        const val OVERSHOOT = 1.35f
        const val ARC_ALPHA = 0.28f
        const val DECLINE_START = 30f
        const val DECLINE_SWEEP = 120f
        const val ACCEPT_START = 150f
        const val ACCEPT_SWEEP = 240f
    }
}

private class MoonImage(val bitmap: Bitmap?, val owned: Boolean) {
    fun release() {
        if (owned) bitmap?.takeIf { !it.isRecycled }?.recycle()
    }
}

/**
 * One decoded logo for the process, at twice the moon's pixel size. A failed
 * decode is not cached, so the next ring tries again. The cached bitmap is
 * never recycled; [MoonImage.release] only recycles a per-view fallback.
 */
private object MoonImages {
    private const val ASSET = "flutter_assets/assets/images/logo.png"
    private var cached: Bitmap? = null

    fun acquire(context: Context): MoonImage {
        val app = context.applicationContext
        synchronized(this) {
            cached?.takeIf { !it.isRecycled }?.let { return MoonImage(it, owned = false) }
        }
        val decoded = decodeLogo(app)
        if (decoded != null) {
            synchronized(this) {
                val current = cached?.takeIf { !it.isRecycled }
                if (current != null) {
                    decoded.recycle()
                    return MoonImage(current, owned = false)
                }
                cached = decoded
                return MoonImage(decoded, owned = false)
            }
        }
        val fallback = launcher(app)
        return MoonImage(fallback, owned = fallback != null)
    }

    private fun decodeLogo(context: Context): Bitmap? {
        return try {
            val target = (MOON_DP * context.resources.displayMetrics.density * 2f)
                .toInt()
                .coerceAtLeast(1)
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            context.assets.open(ASSET).use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight, target)
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            context.assets.open(ASSET).use { BitmapFactory.decodeStream(it, null, options) }
        } catch (_: Exception) {
            null
        }
    }

    private fun sampleSize(width: Int, height: Int, target: Int): Int {
        var sample = 1
        val longest = maxOf(width, height)
        while (longest / (sample * 2) >= target) sample *= 2
        return sample
    }

    private fun launcher(context: Context): Bitmap? {
        val drawable = try {
            context.packageManager.getApplicationIcon(context.packageName)
        } catch (_: Exception) {
            return null
        }
        val size = (MOON_DP * context.resources.displayMetrics.density).toInt().coerceAtLeast(1)
        val rastered = raster(drawable, size)
        val source = rastered.bitmap
        val out = circle(source, size)
        if (rastered.owned) source.recycle()
        return out
    }

    private fun circle(source: Bitmap, size: Int): Bitmap? {
        return try {
            val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            val scale = maxOf(
                size.toFloat() / source.width.coerceAtLeast(1),
                size.toFloat() / source.height.coerceAtLeast(1),
            )
            val matrix = Matrix()
            matrix.setScale(scale, scale)
            matrix.postTranslate(
                (size - source.width * scale) / 2f,
                (size - source.height * scale) / 2f,
            )
            shader.setLocalMatrix(matrix)
            val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.shader = shader }
            val radius = size / 2f
            canvas.drawCircle(radius, radius, radius, paint)
            out
        } catch (_: Exception) {
            null
        }
    }

    private fun raster(drawable: Drawable, size: Int): Rastered {
        val existing = (drawable as? BitmapDrawable)?.bitmap
        if (existing != null) return Rastered(existing, owned = false)
        val width = drawable.intrinsicWidth.takeIf { it > 0 } ?: size
        val height = drawable.intrinsicHeight.takeIf { it > 0 } ?: size
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return Rastered(bitmap, owned = true)
    }

    private data class Rastered(val bitmap: Bitmap, val owned: Boolean)

    private const val MOON_DP = 88f
}
