package com.aliawan.steps

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VehicleFilterTest {
    private val filter = VehicleFilter()
    private var now = 10_000_000L
    private var counted = 0L

    private fun apply(changes: List<VehicleFilter.Change>) { counted -= changes.sumOf { it.steps } }

    private fun step(steps: Long, afterMs: Long) {
        val from = now
        now += afterMs
        counted += steps
        apply(filter.record(listOf(StepMath.Part(0, steps, 0)), from, now))
    }

    private fun walk(minutes: Int) = repeat(minutes * 55) { step(2, 1091) }

    /** A few false steps now and then, as on a bumpy road. */
    private fun bumps(minutes: Int) = repeat(minutes * 2) { step(3, 30_000) }

    @Test
    fun walkingAlwaysCounts() {
        walk(10)
        assertEquals(1100, counted)
    }

    @Test
    fun aDriveBetweenTwoWalksIsLeftOut() {
        walk(5)
        val walked = counted
        val started = now
        bumps(2)
        // The news comes two minutes late.
        apply(filter.enter(started))
        assertTrue(counted - walked <= 3)
        bumps(20)
        assertTrue(counted - walked <= 3)
        val arrived = now
        walk(1)
        apply(filter.leave(arrived))
        assertFalse(filter.since > 0)
        walk(4)
        assertEquals(walked + 550.0, counted.toDouble(), 6.0)
    }

    @Test
    fun pedallingIsNotWalkingHoweverEvenItIs() {
        apply(filter.enter(now))
        walk(30)
        assertEquals(0, counted)
        apply(filter.leave(now))
        walk(1)
        assertEquals(110, counted)
    }

    @Test
    fun aLateReadingIsSplitAtTheEndOfTheRide() {
        apply(filter.enter(now))
        step(1, 1000)
        val arrived = now + 600_000
        apply(filter.leave(arrived))
        // The phone slept: eleven minutes arrive at once, one of them after the ride.
        step(180, 660_000)
        assertEquals(130, counted)
    }

    @Test
    fun repeatedNewsChangesNothing() {
        apply(filter.leave(now))
        apply(filter.enter(now))
        apply(filter.enter(now + 1))
        step(5, 1000)
        assertEquals(0, counted)
        apply(filter.leave(now - 60_000_000))
        assertTrue(filter.since > 0)
    }
}
