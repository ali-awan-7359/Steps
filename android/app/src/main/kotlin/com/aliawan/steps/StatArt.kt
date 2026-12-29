package com.aliawan.steps

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import kotlin.math.max

/** Draws the pictures used in the notification and the widget. */
object StatArt {
    private const val TRACK = 0x40909090

    fun ring(px: Int, fraction: Float, from: Int, to: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val stroke = px * 0.11f
        val box = RectF(stroke / 2, stroke / 2, px - stroke / 2, px - stroke / 2)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = TRACK
        }
        canvas.drawArc(box, 0f, 360f, false, paint)
        if (fraction > 0) {
            paint.color = -0x1000000
            paint.shader = LinearGradient(0f, 0f, px.toFloat(), px.toFloat(), from, to, Shader.TileMode.CLAMP)
            canvas.drawArc(box, -90f, 360f * fraction.coerceIn(0.01f, 1f), false, paint)
        }
        return bitmap
    }

    /** One bar per hour. Hours without steps are dots, so the day keeps its shape. */
    fun hours(width: Int, height: Int, hours: LongArray, from: Int, to: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val slot = width / hours.size.toFloat()
        val bar = slot * 0.62f
        val top = max(hours.max(), 1L)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val gradient = LinearGradient(0f, 0f, 0f, height.toFloat(), to, from, Shader.TileMode.CLAMP)
        hours.forEachIndexed { i, steps ->
            paint.shader = if (steps > 0) gradient else null
            paint.color = if (steps > 0) -0x1000000 else TRACK
            val h = max(bar, height * steps / top.toFloat())
            val x = slot * i + (slot - bar) / 2
            canvas.drawRoundRect(x, height - h, x + bar, height.toFloat(), bar / 2, bar / 2, paint)
        }
        return bitmap
    }
}
