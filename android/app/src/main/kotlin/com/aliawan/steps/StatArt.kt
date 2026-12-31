package com.aliawan.steps

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import kotlin.math.max

/** Draws the pictures used in the notification and the widget. */
object StatArt {
    private const val TRACK = 0x40909090
    private const val LINE = 0xFF56514B.toInt()
    private const val MARKS = 50

    fun ring(px: Int, fraction: Float, accent: Int): Bitmap {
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
            paint.color = accent
            canvas.drawArc(box, -90f, 360f * fraction.coerceIn(0.01f, 1f), false, paint)
        }
        return bitmap
    }

    /** A mark for every fiftieth of the goal, like the dial in the app. */
    fun dial(px: Int, fraction: Float, accent: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            strokeWidth = px * 0.026f
            strokeCap = Paint.Cap.ROUND
        }
        for (i in 0 until MARKS) {
            paint.color = if (fraction * MARKS > i) accent else TRACK
            canvas.drawLine(px / 2f, px * 0.02f, px / 2f, px * 0.115f, paint)
            canvas.rotate(360f / MARKS, px / 2f, px / 2f)
        }
        return bitmap
    }

    /** A line with a dot for every stop, walked as far as [fraction]. */
    fun route(width: Int, height: Int, fraction: Float, stops: List<Float>, accent: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val y = height / 2f
        val r = height * 0.42f
        fun x(f: Float) = r + (width - 2 * r) * f.coerceIn(0f, 1f)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            strokeWidth = height * 0.16f
            strokeCap = Paint.Cap.ROUND
            color = LINE
        }
        canvas.drawLine(x(0f), y, x(1f), y, paint)
        paint.color = accent
        canvas.drawLine(x(0f), y, x(fraction), y, paint)
        for (s in stops) {
            paint.color = if (s <= fraction) accent else LINE
            canvas.drawCircle(x(s), y, r * 0.5f, paint)
        }
        paint.color = 0xFFFFFFFF.toInt()
        canvas.drawCircle(x(fraction), y, r, paint)
        paint.color = accent
        canvas.drawCircle(x(fraction), y, r * 0.62f, paint)
        return bitmap
    }

    /** One bar per hour. Hours without steps are dots, so the day keeps its shape. */
    fun hours(width: Int, height: Int, hours: LongArray, accent: Int): Bitmap {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val slot = width / hours.size.toFloat()
        val bar = slot * 0.62f
        val top = max(hours.max(), 1L)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        hours.forEachIndexed { i, steps ->
            paint.color = if (steps > 0) accent else TRACK
            val h = max(bar, height * steps / top.toFloat())
            val x = slot * i + (slot - bar) / 2
            canvas.drawRoundRect(x, height - h, x + bar, height.toFloat(), bar / 2, bar / 2, paint)
        }
        return bitmap
    }
}
