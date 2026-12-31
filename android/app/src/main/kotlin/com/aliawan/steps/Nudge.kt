package com.aliawan.steps

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import java.util.Calendar

/** At most one reminder a day, near the user's usual walking time, while the goal is still open. */
class Nudge : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val now = System.currentTimeMillis()
        val store = StepStore.get(context)
        // Out walking or driving: look again later instead of interrupting.
        if (isOn(context) && (store.riding || now - store.movedAt < BUSY_MS)) {
            val later = now + RETRY_MS
            if (hourOf(later) < LAST_HOUR) return set(context, later)
        } else if (isOn(context)) {
            show(context, TodayStats.load(context), now)
        }
        schedule(context, now)
    }

    private fun show(context: Context, s: TodayStats, now: Long) {
        val prefs = StepStore.prefs(context)
        val today = StepStore.dayStart(now)
        if (s.paused || prefs.getLong("nudgeDay", 0) == today || hourOf(now) >= LAST_HOUR) return
        val streak = if (prefs.getLong("editDay", 0) == today) prefs.getInt("streak", 0) else 0
        val (title, text) = words(s.goal - s.steps, streak) ?: return
        prefs.edit().putLong("nudgeDay", today).apply()
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Nudges", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        manager.notify(
            ID,
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_steps)
                .setColor(s.accent)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setContentIntent(StepService.openApp(context))
                .setAutoCancel(true)
                // It is about today only.
                .setTimeoutAfter(StepStore.dayStart(now) + DAY_MS - now)
                .build(),
        )
    }

    companion object {
        private const val CHANNEL = "nudges"
        private const val ID = 7003
        private const val BUSY_MS = 600_000L
        private const val RETRY_MS = 2_700_000L
        private const val DAY_MS = 86_400_000L
        private const val LAST_HOUR = 21
        private const val STEPS_PER_MINUTE = 105 // As in the app.

        fun isOn(context: Context) = StepStore.prefs(context).getBoolean("nudge", false)

        /** Title and text for [left] steps to go, or null when there is nothing to say. */
        fun words(left: Long, streak: Int): Pair<String, String>? {
            if (left <= 0) return null
            val minutes = (left + STEPS_PER_MINUTE - 1) / STEPS_PER_MINUTE
            val keep = if (streak > 1) " It keeps your $streak-day streak going." else ""
            return if (minutes <= 60) {
                "${StepService.format(left)} steps left" to
                    "About $minutes ${if (minutes == 1L) "minute" else "minutes"} of walking.$keep"
            } else {
                "Time for a short walk?" to "Ten minutes adds about 1,000 steps. Every bit counts."
            }
        }

        /** The next time after [now], from minutes after midnight for Monday to Sunday. */
        fun next(times: List<Int>, now: Long): Long? {
            if (times.size != 7) return null
            for (day in 0..7) {
                val c = Calendar.getInstance().apply {
                    timeInMillis = StepStore.dayStart(now)
                    add(Calendar.DAY_OF_MONTH, day)
                }
                val minutes = times[(c.get(Calendar.DAY_OF_WEEK) + 5) % 7]
                c.set(Calendar.HOUR_OF_DAY, minutes / 60)
                c.set(Calendar.MINUTE, minutes % 60)
                if (c.timeInMillis > now) return c.timeInMillis
            }
            return null
        }

        fun schedule(context: Context, now: Long = System.currentTimeMillis()) {
            val times = StepStore.prefs(context).getString("nudgeAt", null).orEmpty()
                .split(',').mapNotNull(String::toIntOrNull)
            val at = if (isOn(context)) next(times, now) else null
            if (at == null) alarms(context).cancel(intent(context)) else set(context, at)
        }

        private fun hourOf(t: Long) = Calendar.getInstance().apply { timeInMillis = t }.get(Calendar.HOUR_OF_DAY)
        private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)
        private fun set(context: Context, at: Long) =
            alarms(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent(context))

        private fun intent(context: Context) = PendingIntent.getBroadcast(
            context, 0, Intent(context, Nudge::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
