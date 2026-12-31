package com.aliawan.steps

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.util.Log
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Draws whole widgets, so they can have the app's own lettering and are sharp at
 * every size. Lengths are in dp.
 */
class WidgetArt private constructor(context: Context, private val w: Float, private val h: Float) {
    private val scale = min(context.resources.displayMetrics.density, MAX_DENSITY)
    private val bitmap = Bitmap.createBitmap((w * scale).toInt(), (h * scale).toInt(), Bitmap.Config.ARGB_8888)
    private val canvas = Canvas(bitmap).apply {
        scale(scale, scale)
        clipPath(Path().apply { addRoundRect(RectF(0f, 0f, w, h), RADIUS, RADIUS, Path.Direction.CW) })
    }
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val black = lettering(context, 118, 800)
    private val bold = lettering(context, 100, 650)

    private fun lettering(context: Context, width: Int, weight: Int) =
        Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = font(context)
            fontVariationSettings = "'wdth' $width, 'wght' $weight"
        }

    private fun size(pen: Paint, text: String, wanted: Float, room: Float): Float {
        pen.textSize = wanted
        val width = pen.measureText(text)
        return if (width <= room) wanted else wanted * room / width
    }

    /** Writes [text] with its baseline at [y], smaller if it needs more than [room]. Returns its width. */
    private fun write(
        pen: Paint, text: String, x: Float, y: Float, size: Float, color: Int,
        room: Float = Float.MAX_VALUE, align: Paint.Align = Paint.Align.LEFT,
    ): Float {
        pen.textSize = size(pen, text, size, room)
        pen.color = color
        pen.textAlign = align
        canvas.drawText(text, x, y, pen)
        return pen.measureText(text)
    }

    /** The dial of the app. When the goal is reached it turns into a solid colour. */
    private fun dial(s: TodayStats) {
        val won = s.fraction >= 1
        canvas.drawColor(if (won) s.accent else DARK)
        val on = if (won) INK else s.accent
        val off = if (won) mix(s.accent, INK, .22f) else TRACK
        val r = min(w, h) / 2 - if (h < 100) 8 else 11
        // With room to spare, the number moves out of the dial.
        val wide = w > h * 1.6f
        val cx = if (wide) h / 2 + 4 else w / 2
        val mark = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            strokeCap = Paint.Cap.ROUND
            strokeWidth = r * 0.042f
        }
        for (i in 0 until MARKS) {
            val lit = s.fraction * MARKS > i
            mark.color = if (lit) on else off
            val a = 2 * PI * i / MARKS - PI / 2
            val from = r * if (lit) .78f else .83f
            val to = r * if (lit) 1f else .95f
            canvas.drawLine(
                cx + from * cos(a).toFloat(), h / 2 + from * sin(a).toFloat(),
                cx + to * cos(a).toFloat(), h / 2 + to * sin(a).toFloat(), mark,
            )
        }
        val number = StepService.format(s.steps)
        val ink = if (won) INK else LIGHT
        val soft = if (won) INK else MUTED
        if (wide) {
            write(black, s.percent, cx, h / 2 + r * .14f, r * .4f, ink, r * 1.3f, Paint.Align.CENTER)
            val x = h + 12
            val room = w - x - 16
            val big = size(black, number, min(h * .4f, 56f), room)
            write(black, number, x, h / 2 + big * .22f, big, ink)
            write(bold, s.status, x, h / 2 + big * .22f + 20, 14f, soft, room)
            return
        }
        val big = size(black, number, r * .46f, r * 1.3f)
        write(black, number, w / 2, h / 2 + big * .28f, big, ink, align = Paint.Align.CENTER)
        val below = when {
            s.paused -> "paused"
            s.riding -> "riding"
            else -> "of ${StepService.format(s.goal.toLong())}"
        }
        write(
            bold, below, w / 2, h / 2 + big * .28f + r * .26f, r * .18f,
            soft, r * 1.1f, Paint.Align.CENTER,
        )
    }

    /** A card that fills up with colour as the day goes on. */
    private fun today(s: TodayStats) {
        canvas.drawColor(mix(s.accent, Color.WHITE, .52f))
        fill.color = s.accent
        canvas.drawRect(0f, 0f, w * s.fraction.coerceIn(0f, 1f), h, fill)
        val pad = min(18f, h * .2f)
        val number = StepService.format(s.steps)
        if (h < 100) {
            // One row: the number, and what is left beside it.
            val big = size(black, number, h * .5f, w * .52f)
            val width = write(black, number, pad, h / 2 + big * .36f, big, INK)
            val x = pad + width + 14
            val room = w - x - pad
            if (w < 220) {
                write(bold, s.percent, w - pad, h / 2 + 6, 16f, INK, room, Paint.Align.RIGHT)
            } else {
                write(bold, s.percent, w - pad, h / 2 - 3, 16f, INK, room, Paint.Align.RIGHT)
                write(bold, s.status, w - pad, h / 2 + 15, 13f, INK, room, Paint.Align.RIGHT)
            }
        } else {
            val room = w - 2 * pad
            write(bold, s.percent, w - pad, pad + 13, 18f, INK, align = Paint.Align.RIGHT)
            write(bold, "${s.distance} ${s.distanceUnit}  ·  ${s.kcal} kcal", pad, h - pad, 13f, INK, room)
            write(bold, s.status, pad, h - pad - 20, 15f, INK, room)
            val big = size(black, number, min(h * .36f, 96f), if (h < 140) room - 50 else room)
            write(black, number, pad, h - pad - 40 - big * .16f, big, INK)
        }
    }

    /** The day hour by hour. Leaves the top right corner to the water button. */
    private fun hours(s: TodayStats, now: Int) {
        canvas.drawColor(DARK)
        val pad = 18f
        val room = w - 2 * pad - if (hasButton(w)) BUTTON_W + 8 else 0f
        val big = size(black, StepService.format(s.steps), 34f, room)
        if (h < 105) {
            // Too low for a chart.
            write(black, StepService.format(s.steps), pad, h / 2 + 5, big, LIGHT)
            write(bold, s.status, pad, h / 2 + 24, 14f, MUTED, room)
            return
        }
        write(black, StepService.format(s.steps), pad, pad + 25, big, LIGHT)
        val roomy = h >= 145
        if (roomy) write(bold, s.status, pad, pad + 45, 14f, MUTED, room)
        val labels = h >= 130
        val bottom = h - if (labels) 32f else pad
        val top = pad + if (roomy) 62 else 46
        val slot = (w - 2 * pad) / 24
        val bar = slot * .68f
        val most = max(s.hours.max(), 1L)
        for (i in 0 until 24) {
            val steps = s.hours[i]
            val x = pad + slot * i + (slot - bar) / 2
            val tall = if (steps == 0L) bar else max(bar, (bottom - top) * steps / most)
            fill.color = when {
                steps == 0L -> TRACK
                i == now -> s.accent
                else -> mix(s.accent, DARK, .42f)
            }
            canvas.drawRoundRect(x, bottom - tall, x + bar, bottom, bar / 2, bar / 2, fill)
            if (labels && i % 6 == 0) write(bold, "%02d".format(i), x, h - 14, 11f, MUTED)
        }
    }

    /** The way over the hills: real heights of the stops, dark as far as it was walked. */
    private fun journey(j: JourneyProgress?) {
        canvas.drawColor(SKY)
        val pad = 18f
        val low = h < 100
        val narrow = w < 240
        val top = if (low) 40f else if (narrow) 84f else 66f
        val ridge = ridge(j?.stops ?: SAMPLE, top, h - if (low) 8f else 16f)
        fill.color = mix(SKY, INK, .28f)
        canvas.drawPath(ridge.area(w, h), fill)
        val at = (j?.fraction ?: 0f).coerceIn(0f, 1f)
        val x = (at * w).coerceIn(12f, w - 12)
        canvas.save()
        canvas.clipRect(0f, 0f, x, h)
        fill.color = INK
        canvas.drawPath(ridge.area(w, h), fill)
        canvas.restore()
        val y = ridge.at(x / w)
        fill.color = LIGHT
        canvas.drawCircle(x, y, 9f, fill)
        fill.color = RED
        canvas.drawCircle(x, y, 5.5f, fill)
        val done = j?.done.orEmpty()
        bold.textSize = 14f
        val side = if (done.isEmpty() || narrow) 0f else bold.measureText(done) + 12
        val base = if (low) 26f else 34f
        write(black, j?.name ?: "Pick a journey", pad, base, if (low) 18f else 22f, INK, w - 2 * pad - side)
        if (!narrow) write(bold, done, w - pad, base, 14f, INK, align = Paint.Align.RIGHT)
        if (low) return
        val next = j?.next ?: "Walk somewhere famous"
        write(bold, if (narrow && j != null) done else next, pad, 54f, 14f, INK, w - 2 * pad)
        if (narrow && j != null) write(bold, next, pad, 72f, 13f, INK, w - 2 * pad)
    }

    private class Ridge(val points: List<Pair<Float, Float>>) {
        /** Height of the line at [f] of the way, eased between the stops. */
        fun at(f: Float): Float {
            val next = points.indexOfFirst { it.first >= f }
            if (next <= 0) return if (next == 0) points.first().second else points.last().second
            val (x0, y0) = points[next - 1]
            val (x1, y1) = points[next]
            val t = if (x1 > x0) (f - x0) / (x1 - x0) else 1f
            return y0 + (y1 - y0) * (1 - cos(PI * t).toFloat()) / 2
        }

        fun area(w: Float, h: Float) = Path().apply {
            moveTo(0f, h)
            for (i in 0..80) lineTo(w * i / 80, at(i / 80f))
            lineTo(w, h)
            close()
        }
    }

    private fun ridge(stops: List<JourneyStop>, top: Float, bottom: Float): Ridge {
        val low = stops.minOf { it.height }
        val span = max(stops.maxOf { it.height } - low, 1f)
        val floor = bottom - (bottom - top) * .25f
        return Ridge(stops.map { it.at to floor - (floor - top) * (it.height - low) / span })
    }

    companion object {
        const val BUTTON_W = 92f
        const val BUTTON_H = 44f

        /** Whether the water button fits beside the number. */
        fun hasButton(w: Float) = w >= 220

        private const val MAX_DENSITY = 3f
        private const val RADIUS = 26f
        private const val MARKS = 100
        private const val INK = 0xFF161412.toInt()
        private const val DARK = 0xFF1B1917.toInt()
        private const val LIGHT = 0xFFF7F3EC.toInt()
        private const val MUTED = 0xFFB5AFA6.toInt()
        private const val TRACK = 0xFF3A3632.toInt()
        private const val SKY = 0xFF6FAEFF.toInt()
        private const val WATER = 0xFF5CC3F2.toInt()
        private const val RED = 0xFFFF6B2C.toInt()
        private val SAMPLE = listOf(0f to 0f, .3f to 5f, .45f to 3f, .75f to 10f, 1f to 6f)
            .map { JourneyStop(it.first, it.second) }

        /** The app's own font, which Flutter keeps among its assets. */
        internal var font: Typeface? = null

        private fun font(context: Context): Typeface = font ?: try {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Archivo.ttf").also { font = it }
        } catch (e: RuntimeException) {
            Log.w("WidgetArt", "No font", e)
            Typeface.DEFAULT_BOLD
        }

        private fun draw(context: Context, w: Float, h: Float, what: WidgetArt.() -> Unit) =
            WidgetArt(context, w, h).apply(what).bitmap

        fun dial(context: Context, s: TodayStats, w: Float, h: Float) = draw(context, w, h) { dial(s) }
        fun today(context: Context, s: TodayStats, w: Float, h: Float) = draw(context, w, h) { today(s) }
        fun hours(context: Context, s: TodayStats, w: Float, h: Float, now: Int) =
            draw(context, w, h) { hours(s, now) }
        fun journey(context: Context, j: JourneyProgress?, w: Float, h: Float) = draw(context, w, h) { journey(j) }

        /** A drop and the size of a cup. */
        fun water(context: Context, ml: Int) = draw(context, BUTTON_W, BUTTON_H) {
            canvas.drawColor(Color.TRANSPARENT)
            fill.color = WATER
            canvas.drawRoundRect(0f, 0f, BUTTON_W, BUTTON_H, BUTTON_H / 2, BUTTON_H / 2, fill)
            fill.color = INK
            canvas.drawPath(Path().apply {
                moveTo(22f, 13f)
                cubicTo(24f, 17f, 28.5f, 20.5f, 28.5f, 25f)
                cubicTo(28.5f, 28.8f, 25.6f, 31.5f, 22f, 31.5f)
                cubicTo(18.4f, 31.5f, 15.5f, 28.8f, 15.5f, 25f)
                cubicTo(15.5f, 20.5f, 20f, 17f, 22f, 13f)
                close()
            }, fill)
            write(black, "+$ml", 35f, BUTTON_H / 2 + 5.5f, 15f, INK, BUTTON_W - 47)
        }

        /** [a] with [part] of [b] in it. */
        fun mix(a: Int, b: Int, part: Float): Int {
            fun c(x: Int, y: Int) = (x + (y - x) * part).toInt()
            return Color.rgb(
                c(Color.red(a), Color.red(b)), c(Color.green(a), Color.green(b)), c(Color.blue(a), Color.blue(b)),
            )
        }
    }
}
