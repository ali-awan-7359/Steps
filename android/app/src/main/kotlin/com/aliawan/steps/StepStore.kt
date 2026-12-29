package com.aliawan.steps

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.SystemClock
import android.provider.Settings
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
    SQLiteOpenHelper(context, DB_NAME, null, 1) {

    private class Bucket(var steps: Long = 0, var activeMs: Long = 0)

    private var lastCounter = -1L
    private var lastAt = 0L
    private var bootCount = -1L
    private var lastFlush = 0L
    private val pending = HashMap<Long, Bucket>()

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
        db.execSQL("CREATE TABLE hourly(hour INTEGER PRIMARY KEY, steps INTEGER NOT NULL, active_ms INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE meta(k TEXT PRIMARY KEY, v INTEGER NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    @Synchronized
    fun onReading(counter: Long, at: Long) {
        val boot = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0).toLong()
        if (lastCounter >= 0) {
            val bootedAt = System.currentTimeMillis() - SystemClock.elapsedRealtime()
            val restarted = boot != bootCount || counter < lastCounter
            if (!paused) {
                for (p in StepMath.derive(lastCounter, lastAt, counter, at, restarted, bootedAt) { hourStart(it) }) {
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

    @Synchronized
    fun flush() {
        if (lastCounter < 0) return
        val db = writableDatabase
        db.beginTransaction()
        try {
            for ((hour, b) in pending) {
                val args = arrayOf<Any>(b.steps, b.activeMs, hour)
                db.execSQL("INSERT OR IGNORE INTO hourly VALUES(?, 0, 0)", arrayOf<Any>(hour))
                db.execSQL("UPDATE hourly SET steps = steps + ?, active_ms = active_ms + ? WHERE hour = ?", args)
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

    /** Rows of [hour start, steps, active ms] from [from] onwards. */
    @Synchronized
    fun hourly(from: Long): List<List<Long>> {
        flush()
        val rows = ArrayList<List<Long>>()
        readableDatabase.rawQuery(
            "SELECT hour, steps, active_ms FROM hourly WHERE hour >= ? ORDER BY hour",
            arrayOf(from.toString()),
        ).use {
            while (it.moveToNext()) rows.add(listOf(it.getLong(0), it.getLong(1), it.getLong(2)))
        }
        return rows
    }

    class Today(val steps: Long, val activeMs: Long, val hours: LongArray)

    /** Today by clock hour, including readings that are not saved yet. */
    @Synchronized
    fun today(): Today {
        val start = dayStart(System.currentTimeMillis())
        val hours = LongArray(24)
        var active = 0L
        fun add(hour: Long, steps: Long, activeMs: Long) {
            val h = Calendar.getInstance().apply { timeInMillis = hour }.get(Calendar.HOUR_OF_DAY)
            hours[h] += steps
            active += activeMs
        }
        readableDatabase.rawQuery(
            "SELECT hour, steps, active_ms FROM hourly WHERE hour >= ?", arrayOf(start.toString()),
        ).use { while (it.moveToNext()) add(it.getLong(0), it.getLong(1), it.getLong(2)) }
        for ((hour, b) in pending) if (hour >= start) add(hour, b.steps, b.activeMs)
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
