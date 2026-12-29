package com.aliawan.steps

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews

/** Home-screen widget with today's steps and goal progress. */
class StepWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        update(context, StepStore.get(context).todaySteps())

    companion object {
        fun update(context: Context, steps: Long) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val self = ComponentName(context, StepWidget::class.java)
            if (manager.getAppWidgetIds(self).isEmpty()) return
            val goal = StepStore.prefs(context).getInt("goal", StepService.DEFAULT_GOAL)
            val views = RemoteViews(context.packageName, R.layout.step_widget).apply {
                setTextViewText(R.id.steps, StepService.format(steps))
                setTextViewText(R.id.goal, "of ${StepService.format(goal.toLong())} steps")
                setProgressBar(R.id.progress, goal, steps.coerceAtMost(goal.toLong()).toInt(), false)
                setOnClickPendingIntent(R.id.root, StepService.openApp(context))
            }
            manager.updateAppWidget(self, views)
        }
    }
}
