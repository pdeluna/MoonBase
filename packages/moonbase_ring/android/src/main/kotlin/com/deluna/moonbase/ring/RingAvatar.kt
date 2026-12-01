package com.deluna.moonbase.ring

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable

/**
 * Circle-crops the launcher icon. [record] is reserved for a caller photo;
 * today every ring draws the icon.
 */
internal object RingAvatar {
    @Suppress("UNUSED_PARAMETER")
    fun load(context: Context, record: RingRecord): Bitmap? {
        val drawable = try {
            context.packageManager.getApplicationIcon(context.packageName)
        } catch (_: Exception) {
            return null
        }
        val size = (96 * context.resources.displayMetrics.density).toInt().coerceAtLeast(1)
        val rastered = raster(drawable, size)
        val source = rastered.bitmap
        val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        val scale = maxOf(
            size.toFloat() / source.width.coerceAtLeast(1),
            size.toFloat() / source.height.coerceAtLeast(1),
        )
        val matrix = android.graphics.Matrix()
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
        if (rastered.owned) source.recycle()
        return out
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
}
