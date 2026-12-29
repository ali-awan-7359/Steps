package com.aliawan.steps

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.text.NumberFormat
import java.util.Locale

/** Keeps listening to the step counter while the app is closed. */
class StepService : Service(), SensorEventListener {
    private lateinit var store: StepStore
    private lateinit var notifications: NotificationManager
    private var lastShown = 0L

    private val clockChanges = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = show(force = true)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        store = StepStore.get(this)
        notifications = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(
                NotificationChannel(CH_LIVE, "Step counter", NotificationManager.IMPORTANCE_LOW)
                    .apply { setShowBadge(false) },
            )
            notifications.createNotificationChannel(
                NotificationChannel(CH_GOAL, "Goal reached", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val sensors = getSystemService(SensorManager::class.java)
        sensors.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)?.let {
            sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_DATE_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        ContextCompat.registerReceiver(this, clockChanges, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH else 0
        try {
            ServiceCompat.startForeground(this, ID_LIVE, build(store.todaySteps()), type)
        } catch (e: RuntimeException) {
            // Permission revoked, or a background start was refused. The hardware
            // counter still runs, so opening the app catches up.
            Log.w("StepService", "Could not enter the foreground", e)
            stopSelf()
            return START_NOT_STICKY
        }
        show(force = true)
        return START_STICKY
    }

    override fun onDestroy() {
        getSystemService(SensorManager::class.java).unregisterListener(this)
        unregisterReceiver(clockChanges)
        store.flush()
        super.onDestroy()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(event: SensorEvent) {
        val now = System.currentTimeMillis()
        val age = (SystemClock.elapsedRealtimeNanos() - event.timestamp) / 1_000_000
        // Batched events carry their own time. Ignore stamps from odd clocks.
        val at = if (age in 0..MAX_BATCH_AGE_MS) now - age else now
        store.onReading(event.values[0].toLong(), at)
        show(force = false)
    }

    private fun show(force: Boolean) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastShown < SHOW_EVERY_MS) return
        lastShown = now
        val steps = store.todaySteps()
        notifications.notify(ID_LIVE, build(steps))
        StepWidget.update(this, steps)
        celebrate(steps)
    }

    private fun celebrate(steps: Long) {
        val prefs = StepStore.prefs(this)
        val goal = prefs.getInt("goal", DEFAULT_GOAL)
        val today = StepStore.dayStart(System.currentTimeMillis())
        if (steps < goal || prefs.getLong("goalDay", 0) == today) return
        prefs.edit().putLong("goalDay", today).apply()
        notifications.notify(
            ID_GOAL,
            NotificationCompat.Builder(this, CH_GOAL)
                .setSmallIcon(R.drawable.ic_steps)
                .setContentTitle("Goal reached")
                .setContentText("${format(goal.toLong())} steps done today. Nicely walked!")
                .setContentIntent(openApp(this))
                .setAutoCancel(true)
                .build(),
        )
    }

    private fun build(steps: Long): Notification {
        val prefs = StepStore.prefs(this)
        val goal = prefs.getInt("goal", DEFAULT_GOAL)
        val km = steps * prefs.getFloat("strideM", 0.7f) / 1000
        val imperial = prefs.getBoolean("imperial", false)
        val distance = String.format(
            Locale.getDefault(), "%.2f %s", if (imperial) km / 1.609344f else km, if (imperial) "mi" else "km",
        )
        val kcal = (steps * prefs.getFloat("kcalPerStep", 0.025f)).toInt()
        val detail = if (store.paused) "Counting is paused" else "$distance  ·  $kcal kcal  ·  goal ${format(goal.toLong())}"
        return NotificationCompat.Builder(this, CH_LIVE)
            .setSmallIcon(R.drawable.ic_steps)
            .setContentTitle("${format(steps)} steps")
            .setContentText(detail)
            .setProgress(goal, steps.coerceAtMost(goal.toLong()).toInt(), false)
            .setContentIntent(openApp(this))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    companion object {
        const val DEFAULT_GOAL = 8000
        private const val CH_LIVE = "steps_live"
        private const val CH_GOAL = "steps_goal"
        private const val ID_LIVE = 7001
        private const val ID_GOAL = 7002
        private const val SHOW_EVERY_MS = 3_000L
        private const val MAX_BATCH_AGE_MS = 86_400_000L

        fun format(n: Long): String = NumberFormat.getIntegerInstance().format(n)

        fun hasPermission(context: Context) = Build.VERSION.SDK_INT < 29 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED

        fun hasSensor(context: Context) = context.getSystemService(SensorManager::class.java)
            .getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null

        /** Starts the service, or refreshes its notification if it already runs. */
        fun start(context: Context) {
            if (!hasPermission(context) || !hasSensor(context)) return
            try {
                ContextCompat.startForegroundService(context, Intent(context, StepService::class.java))
            } catch (e: IllegalStateException) {
                Log.w("StepService", "Background start refused", e)
            }
        }

        fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
