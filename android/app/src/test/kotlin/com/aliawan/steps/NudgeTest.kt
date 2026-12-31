package com.aliawan.steps

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class NudgeTest {
    private fun at(day: Int, hour: Int) = Calendar.getInstance().apply {
        clear()
        set(2027, Calendar.JANUARY, day, hour, 0) // The 4th is a Monday.
    }.timeInMillis

    @Test
    fun saysHowFarItIs() {
        assertNull(Nudge.words(0, 5))
        assertEquals("1,200 steps left" to "About 12 minutes of walking.", Nudge.words(1200, 1))
        assertTrue(Nudge.words(50, 9)!!.second.contains("9-day streak"))
        assertEquals("Time for a short walk?", Nudge.words(9000, 9)!!.first)
    }

    @Test
    fun comesAtTheTimeOfThatWeekday() {
        val times = List(7) { (15 + it % 3) * 60 }
        assertEquals(at(4, 15), Nudge.next(times, at(4, 9)))
        assertEquals(at(5, 16), Nudge.next(times, at(4, 15)))
        assertEquals(at(11, 15), Nudge.next(times, at(10, 20)))
        assertNull(Nudge.next(emptyList(), at(4, 9)))
    }
}
