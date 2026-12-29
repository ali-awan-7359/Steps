package com.aliawan.steps

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews

/** Home-screen widget with today's steps and goal progress. */
class StepWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        update(context, TodayStats.load(context))

    companion object {
        fun update(context: Context, s: TodayStats) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val self = ComponentName(context, StepWidget::class.java)
            if (manager.getAppWidgetIds(self).isNotEmpty()) manager.updateAppWidget(self, views(context, s))
        }

        fun views(context: Context, s: TodayStats) =
            RemoteViews(context.packageName, R.layout.step_widget).apply {
                setImageViewBitmap(R.id.ring, StatArt.ring(240, s.fraction, s.from, s.to))
                setTextViewText(R.id.percent, s.percent)
                setTextViewText(R.id.steps, StepService.format(s.steps))
                setTextViewText(R.id.status, s.status)
                setTextViewText(R.id.detail, "${s.distance} ${s.distanceUnit}  ·  ${s.kcal} kcal")
                setOnClickPendingIntent(R.id.root, StepService.openApp(context))
            }
    }
}
