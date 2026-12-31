package com.aliawan.steps

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Typeface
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

    /** In every size people are likely to choose. */
    @Test
    @Config(qualifiers = "w412dp-h915dp-xxhdpi")
    fun widgets() {
        WidgetArt.font = Typeface.createFromFile(System.getProperty("font")!!)
        StepStore.prefs(context).edit().putString("journeyName", "K2 Base Camp").putString(
            "journeyStops",
            "0|Askole|3040\n38.8|Paiju|3450\n55.9|Urdukas|4050\n78|Concordia|4600\n89|K2 Base Camp|5000",
        ).putLong("journeySteps", 65_000).putFloat("strideM", 0.7f).commit()
        val full = stats()
        val part = LongArray(24).also { longArrayOf(120, 900, 1600, 400, 300, 700, 1100, 500, 350).copyInto(it, 7) }
        val s = TodayStats(context, part.sum(), 56 * 60_000L, part, false)
        for (kind in StepWidget.Kind.entries) {
            for ((w, h) in listOf(160 to 72, 160 to 160, 250 to 80, 350 to 72, 350 to 110, 350 to 170, 350 to 350)) {
                draw(StepWidget.views(context, kind, s, w.toFloat(), h.toFloat()), "w-$kind-${w}x$h", w, 0, h)
            }
        }
        draw(StepWidget.views(context, StepWidget.Kind.DIAL, full), "w-DIAL-won", 160, 0, 160)
        val hours = draw(StepWidget.views(context, StepWidget.Kind.HOURS, s), "w-HOURS", 330, 0, 170)
        assertTrue(hours.findViewById<View>(R.id.water).hasOnClickListeners())
        val journey = draw(StepWidget.views(context, StepWidget.Kind.JOURNEY, s), "w-JOURNEY", 330, 0, 110)
        assertEquals(
            "K2 Base Camp, 49.7 of 89 km. Urdukas in 6.2 km",
            journey.findViewById<View>(R.id.picture).contentDescription,
        )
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
