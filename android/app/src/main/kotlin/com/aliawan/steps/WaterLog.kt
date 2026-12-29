package com.aliawan.steps

import android.content.Context

/** Water added from the notification, kept until the app has stored it. */
object WaterLog {
    /** Rows of [time, ml]. */
    @Synchronized
    fun pending(context: Context): List<List<Long>> =
        StepStore.prefs(context).getString("waterPending", null).orEmpty().split(',')
            .mapNotNull { row -> row.split(':').mapNotNull(String::toLongOrNull).takeIf { it.size == 2 } }

    @Synchronized
    fun addCup(context: Context, now: Long) {
        val rows = pending(context)
        // Times double as ids, so two quick taps must differ.
        val at = maxOf(now, (rows.lastOrNull()?.get(0) ?: 0) + 1)
        save(context, rows + listOf(listOf(at, cup(context).toLong())))
    }

    /** Forgets what the app has stored: everything up to and including [last]. */
    @Synchronized
    fun clear(context: Context, last: Long) = save(context, pending(context).filter { it[0] > last })

    fun cup(context: Context) = StepStore.prefs(context).getInt("cupMl", 250)

    /** Millilitres today: what the app knew, plus what was added since. */
    fun today(context: Context, now: Long): Long {
        val start = StepStore.dayStart(now)
        val prefs = StepStore.prefs(context)
        val known = if (prefs.getLong("editDay", 0) == start) prefs.getInt("waterMl", 0) else 0
        return known + pending(context).filter { it[0] >= start }.sumOf { it[1] }
    }

    // Written at once: the process may be stopped right after the tap.
    private fun save(context: Context, rows: List<List<Long>>) {
        StepStore.prefs(context).edit()
            .putString("waterPending", rows.joinToString(",") { "${it[0]}:${it[1]}" })
            .commit()
    }
}
