package com.aliawan.steps

import android.app.NotificationManager
import android.app.job.JobScheduler
import android.content.Context
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = android.app.Application::class)
class UpdateCheckTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()
    private val shown get() = shadowOf(context.getSystemService(NotificationManager::class.java)).allNotifications

    private fun answer(version: String) = """{"tag_name": "v$version", "body": "Faster.", "assets": []}"""

    @Test
    fun saysOnceThatAVersionIsReady() {
        UpdateCheck.tell(context, answer("0.0.1"))
        assertEquals(0, shown.size)
        UpdateCheck.tell(context, answer("99.0.0"))
        assertEquals("Steps 99.0.0 is ready", shown.single().extras.getString("android.title"))
        // The app was opened and showed it.
        UpdateCheck.told(context, "99.0.0")
        assertEquals(0, shown.size)
        UpdateCheck.tell(context, answer("99.0.0"))
        assertEquals(0, shown.size)
        UpdateCheck.tell(context, answer("99.0.1"))
        assertEquals(1, shown.size)
    }

    @Test
    fun comparesNumberByNumber() {
        assertTrue(UpdateCheck.isNewer("1.10.0", "1.9.9"))
        assertFalse(UpdateCheck.isNewer("1.5.0", "1.5.0+9"))
        assertFalse(UpdateCheck.isNewer("1.4.9", "1.5"))
    }

    @Test
    fun isScheduledOnce() {
        UpdateCheck.schedule(context)
        UpdateCheck.schedule(context)
        assertEquals(1, context.getSystemService(JobScheduler::class.java).allPendingJobs.size)
    }
}
