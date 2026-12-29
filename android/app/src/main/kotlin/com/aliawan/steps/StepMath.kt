package com.aliawan.steps

import kotlin.math.max
import kotlin.math.min

/** Works out which hours the steps between two counter readings belong to. */
object StepMath {
    data class Part(val hour: Long, val steps: Long, val activeMs: Long)

    private const val HOUR_MS = 3_600_000L
    private const val LONG_GAP_MS = 600_000L
    private const val FEW_STEPS = 240L

    fun derive(
        lastCounter: Long,
        lastAt: Long,
        counter: Long,
        at: Long,
        restarted: Boolean,
        bootedAt: Long,
        hourStart: (Long) -> Long,
    ): List<Part> {
        // The counter starts again from zero when the phone does.
        val steps = if (restarted) counter else counter - lastCounter
        if (steps <= 0) return emptyList()
        val from = min(if (restarted) max(lastAt, bootedAt) else lastAt, at)
        val gap = at - from
        val longGap = gap > LONG_GAP_MS
        val active = min(gap, steps * if (longGap) 600 else 1000)
        if (!longGap || steps <= FEW_STEPS) return listOf(Part(hourStart(at), steps, active))

        // Many steps after a long silence: the app was not running. Spread them
        // over the hours that passed, as their exact times are unknown.
        val parts = ArrayList<Part>()
        var start = from
        var doneSteps = 0L
        var doneActive = 0L
        while (start < at) {
            val hour = hourStart(start)
            val end = min(at, hour + HOUR_MS)
            val s = steps * (end - from) / gap
            val a = active * (end - from) / gap
            parts.add(Part(hour, s - doneSteps, a - doneActive))
            doneSteps = s
            doneActive = a
            start = end
        }
        return parts
    }

    /** Adds one correction per hour, written as "0,-20,300", and returns the steps gained. */
    fun applyEdits(hours: LongArray, edits: String?): Long {
        val before = hours.sum()
        edits?.split(',')?.forEachIndexed { i, by ->
            if (i < hours.size) hours[i] = maxOf(0L, hours[i] + (by.toLongOrNull() ?: 0L))
        }
        return hours.sum() - before
    }
}
