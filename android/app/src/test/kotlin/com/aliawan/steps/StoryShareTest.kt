package com.aliawan.steps

import android.app.Activity
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.ApplicationInfo
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Looper
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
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

    /** From the tap to the other app, with the real file provider. */
    private fun send(text: String?): Pair<Any?, Intent?> {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        var answer: Any? = null
        val done = CountDownLatch(1)
        val call = MethodCall("send", mapOf("app" to app, "png" to byteArrayOf(1, 2, 3), "text" to text))
        StoryShare(activity).handle(call, object : MethodChannel.Result {
            override fun success(result: Any?) { answer = result; done.countDown() }
            override fun error(code: String, message: String?, details: Any?) { answer = message; done.countDown() }
            override fun notImplemented() = done.countDown()
        })
        repeat(100) {
            shadowOf(Looper.getMainLooper()).idle()
            if (done.await(20, TimeUnit.MILLISECONDS)) return@repeat
        }
        return answer to shadowOf(activity).nextStartedActivity
    }

    @Test
    fun handsOverAPictureTheOtherAppCanRead() {
        install("x.StoryShare" to true)
        val (answer, intent) = send("words")
        assertEquals(true, answer)
        assertEquals("x.StoryShare", intent!!.component!!.className)
        assertEquals("words", intent.getStringExtra(Intent.EXTRA_TEXT))
        assertTrue(intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        val picture = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)!!
        val files = RuntimeEnvironment.getApplication().contentResolver
        assertEquals("image/png", files.getType(picture))
        assertArrayEquals(byteArrayOf(1, 2, 3), files.openInputStream(picture)!!.use { it.readBytes() })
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
