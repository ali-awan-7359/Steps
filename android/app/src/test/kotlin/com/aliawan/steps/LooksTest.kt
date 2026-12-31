package com.aliawan.steps

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import com.google.android.gms.location.DetectedActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Inflates the notification and widget the way the system does, and draws them. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], application = android.app.Application::class)
class LooksTest {
    private val context: Context get() = RuntimeEnvironment.getApplication()
    private val hours = LongArray(24).also {
        longArrayOf(120, 900, 1600, 400, 300, 700, 1100, 500, 350, 900, 1562).copyInto(it, 7)
    }

    private fun stats(paused: Boolean = false) =
        TodayStats(context, hours.sum(), 78 * 60_000L, hours, paused)

    private fun draw(views: RemoteViews, name: String, widthDp: Int, background: Int, heightDp: Int = 0): View {
        val density = context.resources.displayMetrics.density
        val width = (widthDp * density).toInt()
        val view = views.apply(context, FrameLayout(context))
        view.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(
                (heightDp * density).toInt(),
                if (heightDp == 0) View.MeasureSpec.UNSPECIFIED else View.MeasureSpec.EXACTLY,
            ),
        )
        view.layout(0, 0, width, view.measuredHeight)
        val bitmap = Bitmap.createBitmap(width, view.measuredHeight, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap).apply { drawColor(background) })
        File("build/looks").apply { mkdirs() }.resolve("$name.png").outputStream()
            .use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return view
    }

    @Test
    @Config(qualifiers = "w412dp-h915dp-night-xxhdpi")
    fun darkNotification() {
        val n = StepNotification.build(context, "c", stats())
        val small = draw(n.contentView, "small-dark", 340, 0xFF1E1F25.toInt())
        // Android 12 and later give the collapsed view 48 dp.
        assertTrue(small.measuredHeight <= 48 * context.resources.displayMetrics.density)
        assertEquals("8,432", small.findViewById<TextView>(R.id.steps).text)
        val big = draw(n.bigContentView, "big-dark", 340, 0xFF1E1F25.toInt())
        assertTrue(big.measuredHeight <= 210 * context.resources.displayMetrics.density)
        assertEquals("1h 18m", big.findViewById<TextView>(R.id.active).text)
    }

    @Test
    @Config(qualifiers = "w412dp-h915dp-notnight-xxhdpi")
    fun lightNotification() {
        val n = StepNotification.build(context, "c", stats(paused = true))
        draw(n.contentView, "small-light", 340, 0xFFF4F4F8.toInt())
        val big = draw(n.bigContentView, "big-light", 340, 0xFFF4F4F8.toInt())
        assertEquals("Counting is paused", big.findViewById<TextView>(R.id.status).text)
        assertEquals("Resume", n.actions.last().title)
    }

    @Test
    @Config(qualifiers = "w412dp-h915dp-night-xxhdpi")
    fun waterFromTheNotification() {
        val now = System.currentTimeMillis()
        WaterLog.addCup(context, now)
        WaterLog.addCup(context, now)
        assertEquals(500L, WaterLog.today(context, now))
        val n = StepNotification.build(context, "c", stats())
        assertEquals("+ 250 ml water", n.actions.first().title)
        val big = draw(n.bigContentView, "big-water", 340, 0xFF1E1F25.toInt())
        assertEquals("Goal reached!  ·  500 ml water", big.findViewById<TextView>(R.id.status).text)
        WaterLog.clear(context, now)
        assertEquals(250L, WaterLog.today(context, now))
    }

    @Test
    @Config(qualifiers = "w412dp-h915dp-xxhdpi")
    fun widget() {
        draw(StepWidget.views(context, stats()), "widget", 260, 0)
    }

    @Test
    @Config(qualifiers = "w412dp-h915dp-xxhdpi")
    fun otherWidgets() {
        StepStore.prefs(context).edit().putString("journeyName", "K2 Base Camp")
            .putString("journeyStops", "0|Askole\n22|Jhula\n42|Paiju\n89|K2 Base Camp").putLong("journeySteps", 50_000)
            .putFloat("strideM", 0.7f).commit()
        val s = stats()
        // Clear around the rounded corners, for the picture in the README.
        val clear = 0
        draw(StepWidget.dial(context, s), "widget-dial", 150, clear, 150)
        val hours = draw(StepWidget.hours(context, s), "widget-hours", 330, clear, 160)
        assertTrue(hours.findViewById<View>(R.id.water).hasOnClickListeners())
        val journey = draw(StepWidget.journey(context, s), "widget-journey", 330, clear, 88)
        assertEquals("40.9 of 89 km", journey.findViewById<TextView>(R.id.status).text)
        assertEquals("Next: Paiju, 1.1 km", journey.findViewById<TextView>(R.id.detail).text)
    }

    @Test
    fun aRideIsKeptApartFromTheCount() {
        val store = StepStore.get(context)
        val t = System.currentTimeMillis()
        store.onReading(1000, t - 60_000)
        store.onReading(1100, t - 50_000)
        val before = store.today().steps
        store.onRide(DetectedActivity.ON_BICYCLE, true, t - 40_000)
        store.onRide(DetectedActivity.IN_VEHICLE, true, t - 39_000)
        store.onRide(DetectedActivity.ON_BICYCLE, false, t - 38_000)
        store.onReading(1101, t - 30_000)
        store.onReading(1130, t - 5_000)
        assertTrue(store.riding)
        assertTrue(store.today().steps - before <= 1)
        store.countSkipped(0)
        assertEquals(before + 30, store.today().steps)
    }
}
