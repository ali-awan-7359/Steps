package com.aliawan.steps

import kotlin.math.max
import kotlin.math.min

/**
 * Decides which steps were only the shaking of a motorbike, bicycle, car or bus.
 *
 * Android says that a ride began or ended a minute or two late, so recent steps
 * are remembered and judged again when the news arrives. An even rhythm is no
 * proof of walking: pedals and engines have one too.
 */
class VehicleFilter {
    /** Steps to leave out of an hour, or to count after all when negative. */
    data class Change(val hour: Long, val steps: Long)

    private class Bit(val from: Long, val at: Long, val hour: Long, val steps: Long, var skipped: Long = 0)

    /** When the ride under way began, or 0. */
    var since = 0L
    private var lastRide = 0L..0L
    private val recent = ArrayDeque<Bit>()

    /** Judges new steps, counted between [from] and [at]. */
    fun record(parts: List<StepMath.Part>, from: Long, at: Long): List<Change> {
        while (recent.isNotEmpty() && recent.first().at < at - MEMORY_MS) recent.removeFirst()
        val changes = ArrayList<Change>()
        for (p in parts) {
            val bit = Bit(from, at, p.hour, p.steps)
            when {
                since > 0 -> if (from >= since) bit.skipped = p.steps
                // A late reading that began in the ride which has just ended.
                from >= lastRide.first && from < lastRide.last -> bit.skipped = p.steps - walked(bit, lastRide.last)
            }
            if (bit.skipped > 0) changes += Change(bit.hour, bit.skipped)
            recent.addLast(bit)
        }
        return changes
    }

    fun enter(at: Long): List<Change> {
        if (since > 0) return emptyList()
        // The ride began before Android was sure of it: go back to the last walking.
        var start = at
        while (start > at - LOOK_BACK_MS && stepsIn(start - WINDOW_MS, start) < STILL) start -= WINDOW_MS
        since = max(start, 1)
        return recent.filter { it.from >= since && it.skipped < it.steps }.map {
            val more = it.steps - it.skipped
            it.skipped = it.steps
            Change(it.hour, more)
        }
    }

    fun leave(at: Long): List<Change> {
        if (since == 0L || at < since) return emptyList()
        lastRide = since..at
        since = 0
        return recent.filter { it.skipped > 0 && it.at > at }.mapNotNull {
            val back = min(it.skipped, walked(it, at))
            it.skipped -= back
            if (back > 0) Change(it.hour, -back) else null
        }
    }

    /** Forgets everything, as after a restart of the phone. */
    fun clear() {
        since = 0
        lastRide = 0L..0L
        recent.clear()
    }

    /** How many of its steps can have been walked after [from]. */
    private fun walked(b: Bit, from: Long) =
        if (b.from >= from) b.steps else min(b.steps, max(0, b.at - from) * MAX_PER_MINUTE / 60_000)

    private fun stepsIn(from: Long, to: Long) = recent.filter { it.at > from && it.at <= to }.sumOf { it.steps }

    private companion object {
        const val MEMORY_MS = 900_000L
        const val LOOK_BACK_MS = 180_000L
        const val WINDOW_MS = 30_000L
        const val STILL = 12L
        const val MAX_PER_MINUTE = 130L
    }
}
