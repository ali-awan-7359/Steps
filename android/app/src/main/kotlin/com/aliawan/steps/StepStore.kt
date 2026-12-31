package com.aliawan.steps

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.SystemClock
import android.provider.Settings
import com.google.android.gms.location.DetectedActivity
import java.util.Calendar

/**
 * Turns raw values of the hardware step counter into steps per clock hour.
 *
 * The counter only ever grows until the phone restarts, and it keeps counting
 * while this app is not running. The last value seen is saved in the same
 * transaction as the steps derived from it, so if the system kills the app the
 * next reading picks up everything that was missed.
 */
class StepStore private constructor(private val context: Context) :
    SQLiteOpenHelper(context, DB_NAME, null, 2) {

    private class Bucket(var steps: Long = 0, var activeMs: Long = 0, var skipped: Long = 0)

    private var lastCounter = -1L
    private var lastAt = 0L
    private var bootCount = -1L
    private var lastFlush = 0L
    private val pending = HashMap<Long, Bucket>()

    private val filter = VehicleFilter().apply { since = prefs(context).getLong("rideSince", 0) }

    private var rideKind = prefs(context).getInt("rideKind", 0)

    /** On the road right now, as far as Android knows. */
    val riding: Boolean get() = filter.since > 0

    /** When the last step was counted. */
    var movedAt = 0L
        private set

    /** Called on the main thread after every reading. */
    var listener: (() -> Unit)? = null

    var paused: Boolean
        get() = prefs(context).getBoolean("paused", false)
        set(value) = prefs(context).edit().putBoolean("paused", value).apply()

    init {
        readableDatabase.rawQuery("SELECT k, v FROM meta", null).use {
            while (it.moveToNext()) when (it.getString(0)) {
                "counter" -> lastCounter = it.getLong(1)
                "at" -> lastAt = it.getLong(1)
                "boot" -> bootCount = it.getLong(1)
            }
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE hourly(hour INTEGER PRIMARY KEY, steps INTEGER NOT NULL, active_ms INTEGER NOT NULL, skipped INTEGER NOT NULL DEFAULT 0)")
        db.execSQL("CREATE TABLE meta(k TEXT PRIMARY KEY, v INTEGER NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE hourly ADD COLUMN skipped INTEGER NOT NULL DEFAULT 0")
    }

    @Synchronized
    fun onReading(counter: Long, at: Long) {
        val boot = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0).toLong()
        if (lastCounter >= 0) {
            val bootedAt = System.currentTimeMillis() - SystemClock.elapsedRealtime()
            val restarted = boot != bootCount || counter < lastCounter
            if (boot != bootCount) {
                filter.clear()
                saveRide()
            }
            if (!paused) {
                val parts = StepMath.derive(lastCounter, lastAt, counter, at, restarted, bootedAt) { hourStart(it) }
                skip(filter.record(parts, lastAt, at))
                if (parts.isNotEmpty() && !riding) movedAt = at
                for (p in parts) {
                    val b = pending.getOrPut(p.hour) { Bucket() }
                    b.steps += p.steps
                    b.activeMs += p.activeMs
                }
            }
        }
        val first = lastCounter < 0
        lastCounter = counter
        lastAt = at
        bootCount = boot
        if (first || SystemClock.elapsedRealtime() - lastFlush > FLUSH_MS) flush()
        listener?.invoke()
    }

    /** Android noticed at [at] that the user [enters] or leaves an activity. */
    @Synchronized
    fun onRide(activity: Int, enters: Boolean, at: Long) {
        val ride = activity == DetectedActivity.IN_VEHICLE || activity == DetectedActivity.ON_BICYCLE
        if (ride && enters) {
            if (!VehicleReceiver.isOn(context)) return
            rideKind = activity
            skip(filter.enter(at))
        } else if (!ride || activity == rideKind) {
            // The end of a "bicycle" that has since turned out to be a vehicle is no end.
            skip(filter.leave(at))
        }
        saveRide()
        flush()
        listener?.invoke()
    }

    /** Counts the steps that were left out from [from] on after all. */
    @Synchronized
    fun countSkipped(from: Long) {
        flush()
        writableDatabase.execSQL("UPDATE hourly SET skipped = 0 WHERE hour >= ?", arrayOf<Any>(from))
        filter.clear()
        saveRide()
        listener?.invoke()
    }

    private fun skip(changes: List<VehicleFilter.Change>) {
        for (c in changes) pending.getOrPut(c.hour) { Bucket() }.skipped += c.steps
    }

    private fun saveRide() = prefs(context).edit().putLong("rideSince", filter.since).putInt("rideKind", rideKind).apply()

    @Synchronized
    fun flush() {
        if (lastCounter < 0) return
        val db = writableDatabase
        db.beginTransaction()
        try {
            for ((hour, b) in pending) {
                val args = arrayOf<Any>(b.steps, b.activeMs, b.skipped, hour)
                db.execSQL("INSERT OR IGNORE INTO hourly(hour, steps, active_ms) VALUES(?, 0, 0)", arrayOf<Any>(hour))
                db.execSQL("UPDATE hourly SET steps = steps + ?, active_ms = active_ms + ?, skipped = skipped + ? WHERE hour = ?", args)
            }
            for ((k, v) in listOf("counter" to lastCounter, "at" to lastAt, "boot" to bootCount)) {
                val row = ContentValues().apply { put("k", k); put("v", v) }
                db.insertWithOnConflict("meta", null, row, SQLiteDatabase.CONFLICT_REPLACE)
            }
            db.setTransactionSuccessful()
            pending.clear()
        } finally {
            db.endTransaction()
        }
        lastFlush = SystemClock.elapsedRealtime()
    }

    /** Rows of [hour start, steps, active ms, steps left out] from [from] onwards. */
    @Synchronized
    fun hourly(from: Long): List<List<Long>> {
        flush()
        val rows = ArrayList<List<Long>>()
        readableDatabase.rawQuery(
            "SELECT hour, steps, active_ms, skipped FROM hourly WHERE hour >= ? ORDER BY hour",
            arrayOf(from.toString()),
        ).use {
            while (it.moveToNext()) rows.add(List(4, it::getLong))
        }
        return rows
    }

    /** Steps in the hours from [from] up to [to]. */
    @Synchronized
    fun stepsBetween(from: Long, to: Long): Long = readableDatabase.rawQuery(
        "SELECT COALESCE(SUM(steps - skipped), 0) FROM hourly WHERE hour >= ? AND hour < ?",
        arrayOf(from.toString(), to.toString()),
    ).use { if (it.moveToNext()) it.getLong(0) else 0 }

    class Today(val steps: Long, val activeMs: Long, val hours: LongArray)

    /** Today by clock hour, including readings that are not saved yet. */
    @Synchronized
    fun today(): Today {
        val start = dayStart(System.currentTimeMillis())
        val hours = LongArray(24)
        var active = 0L
        fun add(hour: Long, steps: Long, activeMs: Long, skipped: Long) {
            val h = Calendar.getInstance().apply { timeInMillis = hour }.get(Calendar.HOUR_OF_DAY)
            hours[h] += steps - skipped
            active += activeMs - skipped * STEP_MS
        }
        readableDatabase.rawQuery(
            "SELECT hour, steps, active_ms, skipped FROM hourly WHERE hour >= ?", arrayOf(start.toString()),
        ).use { while (it.moveToNext()) add(it.getLong(0), it.getLong(1), it.getLong(2), it.getLong(3)) }
        for ((hour, b) in pending) if (hour >= start) add(hour, b.steps, b.activeMs, b.skipped)
        // The user's own corrections, saved by the app for this day only.
        val prefs = prefs(context)
        if (prefs.getLong("editDay", 0) == start) {
            active += StepMath.applyEdits(hours, prefs.getString("edits", null)) * STEP_MS
        }
        return Today(hours.sum(), active.coerceAtLeast(0), hours)
    }

    /** Forgets all steps but keeps the counter position, so counting resumes from zero. */
    @Synchronized
    fun reset() {
        pending.clear()
        filter.clear()
        saveRide()
        writableDatabase.delete("hourly", null, null)
        listener?.invoke()
    }

    companion object {
        const val DB_NAME = "step_sensor.db"
        private const val FLUSH_MS = 5_000L
        private const val STEP_MS = 545L

        @Volatile
        private var instance: StepStore? = null

        fun get(context: Context): StepStore = instance ?: synchronized(this) {
            instance ?: StepStore(context.applicationContext).also { instance = it }
        }

        fun prefs(context: Context) =
            context.getSharedPreferences("step_config", Context.MODE_PRIVATE)!!

        fun hourStart(t: Long): Long = Calendar.getInstance().run {
            timeInMillis = t
            set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            timeInMillis
        }

        fun dayStart(t: Long): Long = Calendar.getInstance().run {
            timeInMillis = t
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            timeInMillis
        }
    }
}
