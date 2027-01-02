package com.aliawan.steps

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import com.google.android.gms.location.DetectedActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val updater by lazy { UpdateInstaller(this) }
    private val health by lazy { HealthBridge(this) }
    private val backup by lazy { BackupFile(this) }
    private val stories by lazy { StoryShare(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Also without permission to count steps.
        UpdateCheck.schedule(this)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "steps/sensor").setMethodCallHandler(::handle)
        MethodChannel(messenger, "steps/updater").setMethodCallHandler(updater::handle)
        MethodChannel(messenger, "steps/health").setMethodCallHandler(health::handle)
        MethodChannel(messenger, "steps/backup").setMethodCallHandler(backup::handle)
        MethodChannel(messenger, "steps/stories").setMethodCallHandler(stories::handle)
        EventChannel(messenger, "steps/live").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                StepStore.get(this@MainActivity).listener = { events.success(null) }
            }

            override fun onCancel(arguments: Any?) {
                StepStore.get(this@MainActivity).listener = null
            }
        })
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        StepStore.get(this).listener = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        keepAwake(false)
        health.close()
        backup.close()
        super.onDestroy()
    }

    @Deprecated("FlutterActivity has no newer replacement")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!health.onPermissionScreenClosed(requestCode) && !backup.onActivityResult(requestCode, resultCode, data)) super.onActivityResult(requestCode, resultCode, data)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val store = StepStore.get(this)
        when (call.method) {
            "available" -> result.success(StepService.hasSensor(this))
            "hasPermission" -> result.success(StepService.hasPermission(this))
            "requestPermission" -> requestPermission(result)
            "start" -> { StepService.start(this); result.success(null) }
            "hourly" -> result.success(store.hourly(call.argument<Number>("from")!!.toLong()))
            "configure" -> {
                val rides = VehicleReceiver.isOn(this)
                StepStore.prefs(this).edit()
                    .putInt("goal", call.argument<Int>("goal")!!)
                    .putFloat("strideM", call.argument<Double>("strideM")!!.toFloat())
                    .putFloat("kcalPerStep", call.argument<Double>("kcalPerStep")!!.toFloat())
                    .putBoolean("imperial", call.argument<Boolean>("imperial")!!)
                    .putInt("accent", call.argument<Number>("accent")!!.toInt())
                    .putLong("editDay", call.argument<Number>("editDay")!!.toLong())
                    .putString("edits", call.argument<String>("edits"))
                    .putInt("waterMl", call.argument<Int>("waterMl")!!)
                    .putInt("cupMl", call.argument<Int>("cupMl")!!)
                    .putBoolean("skipVehicle", call.argument<Boolean>("skipVehicle")!!)
                    .putBoolean("nudge", call.argument<Boolean>("nudge")!!)
                    .putString("nudgeAt", call.argument<String>("nudgeAt"))
                    .putInt("streak", call.argument<Int>("streak")!!)
                    .putString("journeyName", call.argument<String>("journeyName"))
                    .putString("journeyStops", call.argument<String>("journeyStops"))
                    .putLong("journeySteps", call.argument<Number>("journeySteps")!!.toLong())
                    .apply()
                if (rides != VehicleReceiver.isOn(this)) {
                    VehicleReceiver.listen(this)
                    if (rides) store.onRide(DetectedActivity.WALKING, true, System.currentTimeMillis())
                }
                Nudge.schedule(this)
                StepService.start(this)
                result.success(null)
            }
            "countSkipped" -> {
                store.countSkipped((call.arguments as Number).toLong())
                StepService.start(this)
                result.success(null)
            }
            "pinWidget" -> result.success(StepWidget.pin(this, call.arguments as String))
            "isPaused" -> result.success(store.paused)
            "setPaused" -> {
                store.paused = call.arguments as Boolean
                StepService.start(this)
                result.success(null)
            }
            "pendingWater" -> result.success(WaterLog.pending(this))
            "clearWater" -> { WaterLog.clear(this, (call.arguments as Number).toLong()); result.success(null) }
            "reset" -> { WaterLog.clear(this, Long.MAX_VALUE); store.reset(); StepService.start(this); result.success(null) }
            "keepAwake" -> { keepAwake(call.arguments as Boolean); result.success(null) }
            "batteryUnrestricted" -> result.success(
                getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName),
            )
            "requestBatteryUnrestricted" -> { requestBatteryUnrestricted(); result.success(null) }
            "openSettings" -> {
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun requestPermission(result: MethodChannel.Result) {
        val wanted = buildList {
            if (Build.VERSION.SDK_INT >= 29) add(Manifest.permission.ACTIVITY_RECOGNITION)
            if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (wanted.isEmpty()) return result.success(true)
        if (permissionResult != null) return result.success(StepService.hasPermission(this))
        permissionResult = result
        requestPermissions(wanted.toTypedArray(), REQUEST_STEPS)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (health.onPermissionScreenClosed(requestCode) || requestCode != REQUEST_STEPS) return
        permissionResult?.success(StepService.hasPermission(this))
        permissionResult = null
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryUnrestricted() {
        startActivity(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")),
        )
    }

    /** Keeps the CPU running so workout cues arrive on time with the screen off. */
    private fun keepAwake(on: Boolean) {
        if (on && wakeLock == null) {
            wakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "steps:workout")
                .apply { acquire(MAX_WORKOUT_MS) }
        } else if (!on) {
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = null
        }
    }

    private companion object {
        const val REQUEST_STEPS = 41
        const val MAX_WORKOUT_MS = 12 * 3_600_000L
    }
}
