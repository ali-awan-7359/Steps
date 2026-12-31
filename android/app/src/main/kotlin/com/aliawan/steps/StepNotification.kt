package com.aliawan.steps

import android.app.Notification
import android.content.Context
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import java.util.Locale

/** Today in numbers, worked out from the settings the app saved for us. */
class TodayStats(context: Context, val steps: Long, val activeMs: Long, val hours: LongArray, val paused: Boolean, val riding: Boolean = false) {
    private val prefs = StepStore.prefs(context)
    val goal = prefs.getInt("goal", StepService.DEFAULT_GOAL).coerceAtLeast(1)
    val accent = prefs.getInt("accent", 0xFFFF6B2C.toInt())
    val fraction = steps / goal.toFloat()
    val percent = "${(fraction * 100).toInt()}%"
    private val imperial = prefs.getBoolean("imperial", false)
    val distanceUnit = if (imperial) "mi" else "km"
    val distance: String = String.format(
        Locale.getDefault(), "%.2f",
        steps * prefs.getFloat("strideM", 0.7f) / if (imperial) 1609.344f else 1000f,
    )
    val kcal = (steps * prefs.getFloat("kcalPerStep", 0.025f)).toInt().toString()
    val active: String = (activeMs / 60_000).let { if (it >= 60) "${it / 60}h ${it % 60}m" else "$it min" }
    val status = when {
        paused -> "Counting is paused"
        riding -> "On the road, not counting"
        steps >= goal -> "Goal reached!"
        else -> "${StepService.format(goal - steps)} to go"
    }

    companion object {
        fun load(context: Context): TodayStats {
            val store = StepStore.get(context)
            val today = store.today()
            return TodayStats(context, today.steps, today.activeMs, today.hours, store.paused, store.riding)
        }
    }
}

object StepNotification {
    fun build(context: Context, channel: String, s: TodayStats): Notification {
        val water = WaterLog.today(context, System.currentTimeMillis())
        val text = if (water > 0) "${s.status}  ·  ${StepService.format(water)} ml water" else s.status
        val small = RemoteViews(context.packageName, R.layout.notification_small).apply { common(s) }
        val big = RemoteViews(context.packageName, R.layout.notification_big).apply {
            common(s)
            setTextViewText(R.id.status, text)
            setTextViewText(R.id.active, s.active)
            setImageViewBitmap(R.id.hours, StatArt.hours(480, 72, s.hours, s.accent))
        }
        return NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_steps)
            .setColor(s.accent)
            // Used by watches, screen readers and launchers that skip custom views.
            .setContentTitle("${StepService.format(s.steps)} steps")
            .setContentText(text)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(small)
            .setCustomBigContentView(big)
            .setContentIntent(StepService.openApp(context))
            .addAction(0, "+ ${WaterLog.cup(context)} ml water", StepService.addWater(context))
            .addAction(0, if (s.paused) "Resume" else "Pause", StepService.togglePause(context))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun RemoteViews.common(s: TodayStats) {
        setImageViewBitmap(R.id.ring, StatArt.ring(168, s.fraction, s.accent))
        setTextViewText(R.id.percent, s.percent)
        setTextViewText(R.id.steps, StepService.format(s.steps))
        setTextViewText(R.id.goal, "/ ${StepService.format(s.goal.toLong())}")
        setTextViewText(R.id.distance, "${s.distance} ${s.distanceUnit}")
        setTextViewText(R.id.kcal, "${s.kcal} kcal")
        setViewVisibility(R.id.goal, View.VISIBLE)
    }
}
