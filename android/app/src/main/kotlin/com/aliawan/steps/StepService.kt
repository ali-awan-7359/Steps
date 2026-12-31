package com.aliawan.steps

import android.Manifest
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
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.text.NumberFormat

/** Keeps listening to the step counter while the app is closed. */
class StepService : Service(), SensorEventListener {
    private lateinit var store: StepStore
    private lateinit var notifications: NotificationManager
    private var lastShown = 0L
    private var lastDrawn = 0L
    private val handler = Handler(Looper.getMainLooper())

    /** Widgets are whole pictures, so they are drawn less often than the notification. */
    private val draw = Runnable {
        lastDrawn = SystemClock.elapsedRealtime()
        StepWidget.update(this, TodayStats.load(this))
    }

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
        VehicleReceiver.listen(this)
        Nudge.schedule(this)
        UpdateCheck.schedule(this)
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_DATE_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        ContextCompat.registerReceiver(this, clockChanges, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            // The counter may hold steps back while the screen is off.
            ACTION_RIDE -> getSystemService(SensorManager::class.java).flush(this)
            ACTION_TOGGLE -> store.paused = !store.paused
            ACTION_WATER -> {
                WaterLog.addCup(this, System.currentTimeMillis())
                store.listener?.invoke()
            }
        }
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH else 0
        try {
            ServiceCompat.startForeground(this, ID_LIVE, StepNotification.build(this, CH_LIVE, TodayStats.load(this)), type)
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
        handler.removeCallbacks(draw)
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
        val today = TodayStats.load(this)
        notifications.notify(ID_LIVE, StepNotification.build(this, CH_LIVE, today))
        val wait = lastDrawn + DRAW_EVERY_MS - now
        handler.removeCallbacks(draw)
        if (force || wait <= 0) draw.run() else handler.postDelayed(draw, wait)
        celebrate(today.steps)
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

    companion object {
        const val DEFAULT_GOAL = 8000
        private const val ACTION_TOGGLE = "com.aliawan.steps.TOGGLE_PAUSE"
        private const val ACTION_RIDE = "com.aliawan.steps.RIDE"
        private const val ACTION_WATER = "com.aliawan.steps.ADD_WATER"
        private const val CH_LIVE = "steps_live"
        private const val CH_GOAL = "steps_goal"
        private const val ID_LIVE = 7001
        private const val ID_GOAL = 7002
        private const val SHOW_EVERY_MS = 3_000L
        private const val DRAW_EVERY_MS = 15_000L
        private const val MAX_BATCH_AGE_MS = 86_400_000L

        fun format(n: Long): String = NumberFormat.getIntegerInstance().format(n)

        fun hasPermission(context: Context) = Build.VERSION.SDK_INT < 29 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED

        fun hasSensor(context: Context) = context.getSystemService(SensorManager::class.java)
            .getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null

        fun rideChanged(context: Context) = start(context, ACTION_RIDE)

        /** Starts the service, or refreshes its notification if it already runs. */
        fun start(context: Context, action: String? = null) {
            if (!hasPermission(context) || !hasSensor(context)) return
            try {
                ContextCompat.startForegroundService(context, Intent(context, StepService::class.java).setAction(action))
            } catch (e: IllegalStateException) {
                Log.w("StepService", "Background start refused", e)
            }
        }

        fun togglePause(context: Context): PendingIntent = PendingIntent.getForegroundService(
            context, 1, Intent(context, StepService::class.java).setAction(ACTION_TOGGLE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        fun addWater(context: Context): PendingIntent = PendingIntent.getForegroundService(
            context, 2, Intent(context, StepService::class.java).setAction(ACTION_WATER),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
