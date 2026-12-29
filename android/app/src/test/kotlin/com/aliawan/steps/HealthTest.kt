package com.aliawan.steps

import android.app.Activity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(application = android.app.Application::class)
class HealthTest {
    private class Answer : MethodChannel.Result {
        var error: String? = null
        override fun success(result: Any?) = Unit
        override fun error(code: String, message: String?, details: Any?) { error = message ?: code }
        override fun notImplemented() { error = "not implemented" }
    }

    /** From Android 14 the request is an ordinary permission dialog; no other app's screen exists. */
    @Test
    @Config(sdk = [35])
    fun asksForHealthPermissionsOnNewAndroid() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val answer = Answer()
        HealthBridge(activity).handle(MethodCall("request", null), answer)
        assertNull(answer.error)
        val asked = shadowOf(activity).lastRequestedPermission
        assertTrue(asked.requestedPermissions.contains("android.permission.health.READ_STEPS"))
        assertEquals(42, asked.requestCode)
    }
}
