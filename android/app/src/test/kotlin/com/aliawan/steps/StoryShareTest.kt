package com.aliawan.steps

import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ApplicationInfo
import android.content.pm.ResolveInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class StoryShareTest {
    private val app = "com.instagram.android"

    @Suppress("DEPRECATION")
    private fun install(vararg activities: Pair<String, Boolean>) {
        val context = RuntimeEnvironment.getApplication()
        for ((name, open) in activities) {
            shadowOf(context.packageManager).addResolveInfoForIntent(
                Intent(Intent.ACTION_SEND).setType("image/png").setPackage(app),
                ResolveInfo().apply {
                    activityInfo = ActivityInfo().apply {
                        packageName = app
                        this.name = name
                        exported = open
                        applicationInfo = ApplicationInfo().apply { packageName = app }
                    }
                },
            )
        }
    }

    @Test
    fun picksTheStoryEditor() {
        install("x.FeedShare" to true, "x.CustomStoryShare" to true, "x.StoryShare" to true, "x.Story" to false)
        assertEquals("x.StoryShare", StoryShare.editor(RuntimeEnvironment.getApplication(), app)?.className)
    }

    @Test
    fun leavesTheChoiceToTheAppWithoutOne() {
        install("x.FeedShare" to true)
        assertNull(StoryShare.editor(RuntimeEnvironment.getApplication(), app))
    }
}
