package com.aliawan.steps

import org.junit.Assert.assertEquals
import org.junit.Test

class StepMathTest {
    private val hour = 3_600_000L
    private val t0 = 1000 * hour

    private fun derive(last: Long, lastAt: Long, now: Long, at: Long, restarted: Boolean = false, bootedAt: Long = 0) =
        StepMath.derive(last, lastAt, now, at, restarted, bootedAt) { it - it % hour }

    @Test
    fun ordinaryStepsGoToTheCurrentHour() =
        assertEquals(listOf(StepMath.Part(t0, 10, 5_000)), derive(100, t0, 110, t0 + 5_000))

    @Test
    fun noNewSteps() = assertEquals(emptyList<StepMath.Part>(), derive(100, t0, 100, t0 + 5_000))

    @Test
    fun firstStepsAfterSleepingBelongToNow() =
        assertEquals(listOf(StepMath.Part(t0 + 8 * hour, 5, 3_000)), derive(100, t0, 105, t0 + 8 * hour))

    @Test
    fun missedStepsAreSpreadWithoutLosingAny() {
        val parts = derive(0, t0 + hour / 2, 3001, t0 + 3 * hour)
        assertEquals(listOf(t0, t0 + hour, t0 + 2 * hour), parts.map { it.hour })
        assertEquals(3001, parts.sumOf { it.steps })
        assertEquals(3001 * 600L, parts.sumOf { it.activeMs })
        assertEquals(600, parts.first().steps)
    }

    @Test
    fun afterARestartTheWholeCounterIsNew() {
        val parts = derive(9000, t0, 1000, t0 + 5 * hour, restarted = true, bootedAt = t0 + 4 * hour)
        assertEquals(listOf(StepMath.Part(t0 + 4 * hour, 1000, 600_000)), parts)
    }

    @Test
    fun aClockSetBackDoesNotLoseSteps() =
        assertEquals(20, derive(100, t0 + hour, 120, t0).sumOf { it.steps })

    @Test
    fun editsChangeHoursButNeverBelowZero() {
        val hours = longArrayOf(100, 50, 0)
        assertEquals(250, StepMath.applyEdits(hours, "0,-80,300"))
        assertEquals(listOf(100L, 0L, 300L), hours.toList())
        assertEquals(0, StepMath.applyEdits(hours, null))
    }
}
