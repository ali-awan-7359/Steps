package com.aliawan.steps

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.core.os.BundleCompat
import java.util.Calendar
import java.util.Locale

/** A home-screen widget: one picture, drawn for the size it has on the screen. */
open class StepWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        update(context, TodayStats.load(context))

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        update(context, TodayStats.load(context))

    /** Which widget it is, its class and the size to assume until the home screen tells. */
    enum class Kind(val type: Class<out StepWidget>, val width: Float, val height: Float) {
        TODAY(StepWidget::class.java, 250f, 80f),
        DIAL(DialWidget::class.java, 160f, 160f),
        HOURS(HoursWidget::class.java, 330f, 170f),
        JOURNEY(JourneyWidget::class.java, 330f, 110f),
    }

    companion object {
        fun update(context: Context, s: TodayStats) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for (kind in Kind.entries) {
                for (id in manager.getAppWidgetIds(ComponentName(context, kind.type))) {
                    manager.updateAppWidget(id, fitted(context, kind, s, manager.getAppWidgetOptions(id)))
                }
            }
        }

        /** Drawn for every size the home screen shows it in, such as upright and on its side. */
        private fun fitted(context: Context, kind: Kind, s: TodayStats, options: Bundle): RemoteViews {
            if (Build.VERSION.SDK_INT >= 31) {
                val sizes = BundleCompat.getParcelableArrayList(
                    options, AppWidgetManager.OPTION_APPWIDGET_SIZES, SizeF::class.java,
                ).orEmpty().distinct().take(2)
                if (sizes.isNotEmpty()) {
                    return RemoteViews(sizes.associateWith { views(context, kind, s, it.width, it.height) })
                }
            }
            // Upright, a widget is as narrow and as tall as it gets.
            val w = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).toFloat()
            val h = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).toFloat()
            return if (w > 0 && h > 0) views(context, kind, s, w, h) else views(context, kind, s)
        }

        fun views(
            context: Context, kind: Kind, s: TodayStats, width: Float = kind.width, height: Float = kind.height,
        ): RemoteViews {
            val w = width.coerceIn(60f, 700f)
            val h = height.coerceIn(48f, 500f)
            val steps = "${StepService.format(s.steps)} steps, ${s.status}"
            val layout = if (kind == Kind.HOURS) R.layout.hours_widget else R.layout.step_widget
            return RemoteViews(context.packageName, layout).apply {
                val j = if (kind == Kind.JOURNEY) JourneyProgress.load(context, s.steps) else null
                val picture = when (kind) {
                    Kind.TODAY -> WidgetArt.today(context, s, w, h)
                    Kind.DIAL -> WidgetArt.dial(context, s, w, h)
                    Kind.HOURS -> WidgetArt.hours(
                        context, s, w, h, Calendar.getInstance().get(Calendar.HOUR_OF_DAY),
                    )
                    Kind.JOURNEY -> WidgetArt.journey(context, j, w, h)
                }
                setImageViewBitmap(R.id.picture, picture)
                setContentDescription(
                    R.id.picture,
                    if (kind != Kind.JOURNEY) steps
                    else j?.let { "${it.name}, ${it.done}. ${it.next}" } ?: "No journey yet",
                )
                setOnClickPendingIntent(R.id.picture, StepService.openApp(context))
                if (kind == Kind.HOURS) {
                    val cup = WaterLog.cup(context)
                    setViewVisibility(R.id.water, if (WidgetArt.hasButton(w)) View.VISIBLE else View.GONE)
                    setImageViewBitmap(R.id.water, WidgetArt.water(context, cup))
                    setContentDescription(R.id.water, "Add $cup ml of water")
                    setOnClickPendingIntent(R.id.water, StepService.addWater(context))
                }
            }
        }

        /** Asks the home screen to add a widget. False if it cannot be asked. */
        fun pin(context: Context, name: String): Boolean {
            val manager = AppWidgetManager.getInstance(context) ?: return false
            val kind = Kind.entries.find { it.name.equals(name, ignoreCase = true) } ?: return false
            return manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(context, kind.type), null, null)
        }
    }
}

class DialWidget : StepWidget()
class HoursWidget : StepWidget()
class JourneyWidget : StepWidget()

/** A stop at a part of the way, with its height above the sea. */
class JourneyStop(val at: Float, val height: Float)

/** How far the journey chosen in the app has come, with today's steps up to now. */
class JourneyProgress(val name: String, val fraction: Float, val stops: List<JourneyStop>, val done: String, val next: String) {
    companion object {
        fun load(context: Context, today: Long): JourneyProgress? {
            val prefs = StepStore.prefs(context)
            val name = prefs.getString("journeyName", null).orEmpty()
            val stops = prefs.getString("journeyStops", null).orEmpty().split('\n').mapNotNull { row ->
                val part = row.split('|')
                part[0].toFloatOrNull()?.let { Triple(it, part.getOrElse(1) { "" }, part.getOrNull(2)?.toFloatOrNull() ?: 0f) }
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
                name, km / total, stops.map { JourneyStop(it.first / total, it.third) },
                "${distance(km, 1)} of ${distance(total, 0)} $unit",
                if (next == null) "You made it!" else "${next.second} in ${distance(next.first - km, 1)} $unit",
            )
        }
    }
}
