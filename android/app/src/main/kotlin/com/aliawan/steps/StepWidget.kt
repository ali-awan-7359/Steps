package com.aliawan.steps

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.widget.RemoteViews
import java.util.Locale

/** Home-screen widget with today's steps and goal progress. */
open class StepWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        update(context, TodayStats.load(context))

    companion object {
        private val all = mapOf(
            "today" to (StepWidget::class.java to ::views),
            "dial" to (DialWidget::class.java to ::dial),
            "hours" to (HoursWidget::class.java to ::hours),
            "journey" to (JourneyWidget::class.java to ::journey),
        )

        fun update(context: Context, s: TodayStats) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for ((type, draw) in all.values) {
                val self = ComponentName(context, type)
                if (manager.getAppWidgetIds(self).isNotEmpty()) manager.updateAppWidget(self, draw(context, s))
            }
        }

        /** Asks the home screen to add a widget. False if it cannot be asked. */
        fun pin(context: Context, name: String): Boolean {
            val manager = AppWidgetManager.getInstance(context) ?: return false
            val type = all[name]?.first ?: return false
            return Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(context, type), null, null)
        }

        private fun remote(context: Context, layout: Int) = RemoteViews(context.packageName, layout).apply {
            setOnClickPendingIntent(R.id.root, StepService.openApp(context))
        }

        fun views(context: Context, s: TodayStats) = remote(context, R.layout.step_widget).apply {
            setImageViewBitmap(R.id.ring, StatArt.ring(240, s.fraction, s.accent))
            setTextViewText(R.id.percent, s.percent)
            setTextViewText(R.id.steps, StepService.format(s.steps))
            setTextViewText(R.id.status, s.status)
            setTextViewText(R.id.detail, "${s.distance} ${s.distanceUnit}  ·  ${s.kcal} kcal")
        }

        fun dial(context: Context, s: TodayStats) = remote(context, R.layout.dial_widget).apply {
            setImageViewBitmap(R.id.ring, StatArt.dial(420, s.fraction, s.accent))
            setTextViewText(R.id.steps, StepService.format(s.steps))
            setTextViewText(R.id.percent, s.percent)
        }

        fun hours(context: Context, s: TodayStats) = remote(context, R.layout.hours_widget).apply {
            setTextViewText(R.id.steps, StepService.format(s.steps))
            setTextViewText(R.id.status, s.status)
            setImageViewBitmap(R.id.hours, StatArt.hours(720, 150, s.hours, s.accent))
            setTextViewText(R.id.water, "+ ${WaterLog.cup(context)} ml")
            setContentDescription(R.id.water, "Add ${WaterLog.cup(context)} ml of water")
            setOnClickPendingIntent(R.id.water, StepService.addWater(context))
        }

        fun journey(context: Context, s: TodayStats) = remote(context, R.layout.journey_widget).apply {
            val j = JourneyProgress.load(context, s.steps)
            setTextViewText(R.id.title, j?.name ?: "No journey yet")
            setTextViewText(R.id.status, j?.done ?: "Choose one in the app")
            setTextViewText(R.id.detail, j?.next ?: "Walk somewhere famous")
            setImageViewBitmap(R.id.route, StatArt.route(720, 54, j?.fraction ?: 0f, j?.stops ?: listOf(0f, 1f), s.accent))
        }
    }
}

class DialWidget : StepWidget()
class HoursWidget : StepWidget()
class JourneyWidget : StepWidget()

/** How far the journey chosen in the app has come, with today's steps up to now. */
class JourneyProgress(val name: String, val fraction: Float, val stops: List<Float>, val done: String, val next: String) {
    companion object {
        fun load(context: Context, today: Long): JourneyProgress? {
            val prefs = StepStore.prefs(context)
            val name = prefs.getString("journeyName", null).orEmpty()
            val stops = prefs.getString("journeyStops", null).orEmpty().split('\n').mapNotNull { row ->
                row.substringBefore('|').toFloatOrNull()?.let { it to row.substringAfter('|') }
            }
            if (name.isEmpty() || stops.isEmpty() || stops.last().first <= 0) return null
            // Steps up to the last day the app was open; the days since come from the counter.
            val before = prefs.getLong("journeySteps", 0) +
                StepStore.get(context).stepsBetween(prefs.getLong("editDay", 0), StepStore.dayStart(System.currentTimeMillis()))
            val total = stops.last().first
            val km = ((before + today) * prefs.getFloat("strideM", 0.7f) / 1000).coerceAtMost(total)
            val imperial = prefs.getBoolean("imperial", false)
            fun distance(km: Float, digits: Int) = String.format(
                Locale.getDefault(), "%.${digits}f", if (imperial) km / 1.609344f else km,
            )
            val unit = if (imperial) "mi" else "km"
            val next = stops.firstOrNull { it.first > km }
            return JourneyProgress(
                name, km / total, stops.map { it.first / total },
                "${distance(km, 1)} of ${distance(total, 0)} $unit",
                if (next == null) "You made it!" else "Next: ${next.second}, ${distance(next.first - km, 1)} $unit",
            )
        }
    }
}
