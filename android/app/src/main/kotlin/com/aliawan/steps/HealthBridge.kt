package com.aliawan.steps

import android.app.Activity
import android.os.Build
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.HealthConnectFeatures
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HydrationRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Mass
import androidx.health.connect.client.units.Volume
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.reflect.KClass

/**
 * Exchanges data with Health Connect, which Samsung Health, Google Health and
 * others share. Reads skip our own records, so nothing comes back twice.
 */
class HealthBridge(private val activity: Activity) {
    private val scope = MainScope()
    private var waiting: MethodChannel.Result? = null
    private val client by lazy { HealthConnectClient.getOrCreate(activity.applicationContext) }
    private val phone = Device(type = Device.TYPE_PHONE)

    private val permissions = setOf(
        HealthPermission.getReadPermission(StepsRecord::class),
        HealthPermission.getWritePermission(StepsRecord::class),
        HealthPermission.getReadPermission(WeightRecord::class),
        HealthPermission.getWritePermission(WeightRecord::class),
        HealthPermission.getReadPermission(SleepSessionRecord::class),
        HealthPermission.getWritePermission(ExerciseSessionRecord::class),
        HealthPermission.getWritePermission(HydrationRecord::class),
    )

    /** Without it, only the last 30 days before the first permission can be read. */
    private val history = HealthPermission.PERMISSION_READ_HEALTH_DATA_HISTORY

    private fun hasHistory() = try {
        client.features.getFeatureStatus(HealthConnectFeatures.FEATURE_READ_HEALTH_DATA_HISTORY) ==
            HealthConnectFeatures.FEATURE_STATUS_AVAILABLE
    } catch (_: RuntimeException) {
        false // Only an extra; the rest can still be asked for.
    }

    fun close() = scope.cancel()

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(
                when (HealthConnectClient.getSdkStatus(activity)) {
                    HealthConnectClient.SDK_AVAILABLE -> "ready"
                    HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "update"
                    else -> "missing"
                },
            )
            "history" -> answer(result) { history in client.permissionController.getGrantedPermissions() }
            "request" -> request(result)
            "read" -> answer(result) {
                read(
                    Instant.ofEpochMilli(call.argument<Number>("from")!!.toLong()),
                    Instant.ofEpochMilli(call.argument<Number>("stepsBefore")!!.toLong()),
                )
            }
            "write" -> answer(result) { write(call) }
            else -> result.notImplemented()
        }
    }

    private fun request(result: MethodChannel.Result) {
        if (waiting != null) return result.success(0)
        try {
            val wanted = if (hasHistory()) permissions + history else permissions
            if (Build.VERSION.SDK_INT >= 34) {
                // Part of Android itself since version 14, where these are ordinary
                // permissions and the older app's screen no longer exists.
                activity.requestPermissions(wanted.toTypedArray(), REQUEST)
            } else {
                @Suppress("DEPRECATION")
                activity.startActivityForResult(
                    PermissionController.createRequestPermissionResultContract().createIntent(activity, wanted),
                    REQUEST,
                )
            }
            waiting = result
        } catch (e: Exception) {
            result.error("health", e.message, null)
        }
    }

    /** The permission screen has closed, whichever way it was opened. */
    fun onPermissionScreenClosed(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        waiting?.let { answer(it) { granted().size } }
        waiting = null
        return true
    }

    private fun answer(result: MethodChannel.Result, work: suspend () -> Any?) {
        scope.launch {
            try {
                result.success(work())
            } catch (e: Exception) {
                result.error("health", e.message, null)
            }
        }
    }

    private suspend fun granted() =
        client.permissionController.getGrantedPermissions().intersect(permissions)

    private suspend inline fun <reified T : Record> all(from: Instant, to: Instant): List<T> {
        if (HealthPermission.getReadPermission(T::class) !in granted() || !from.isBefore(to)) return emptyList()
        val out = ArrayList<T>()
        pages(T::class, from, to) { out += it }
        return out
    }

    /** Hands over other apps' records page by page: years of steps are too many to hold at once. */
    private suspend fun <T : Record> pages(type: KClass<T>, from: Instant, to: Instant, use: (List<T>) -> Unit) {
        var token: String? = null
        do {
            val page = client.readRecords(
                ReadRecordsRequest(type, TimeRangeFilter.between(from, to), pageSize = 1000, pageToken = token),
            )
            use(page.records.filter { it.metadata.dataOrigin.packageName != activity.packageName })
            token = page.pageToken
        } while (token != null)
    }

    private suspend fun read(from: Instant, stepsBefore: Instant): Map<String, Any> {
        // Several apps may report the same walk. Add up each app on its own and
        // use the one that counted most in that hour.
        val hours = HashMap<Long, HashMap<String, Double>>()
        fun add(r: StepsRecord) {
            val start = r.startTime.toEpochMilli()
            val end = minOf(r.endTime, stepsBefore).toEpochMilli()
            val length = (r.endTime.toEpochMilli() - start).coerceAtLeast(1)
            var t = start
            while (t < end) {
                val hour = StepStore.hourStart(t)
                val until = minOf(end, hour + 3_600_000L)
                hours.getOrPut(hour) { HashMap() }
                    .merge(r.metadata.dataOrigin.packageName, r.count * (until - t) / length.toDouble(), Double::plus)
                t = until
            }
        }
        if (HealthPermission.getReadPermission(StepsRecord::class) in granted() && from.isBefore(stepsBefore)) {
            pages(StepsRecord::class, from, stepsBefore) { it.forEach(::add) }
        }
        val now = Instant.now()
        return mapOf(
            "steps" to hours.map { (hour, apps) -> listOf(hour, Math.round(apps.values.max())) },
            "weights" to all<WeightRecord>(from, now).map { listOf(it.time.toEpochMilli(), it.weight.inKilograms) },
            "sleep" to all<SleepSessionRecord>(from, now)
                .map { listOf(it.startTime.toEpochMilli(), it.endTime.toEpochMilli()) },
        )
    }

    private fun offset(t: Instant): ZoneOffset = ZoneId.systemDefault().rules.getOffset(t)

    /** Writes with stable ids, so sending the same thing again replaces it. */
    private suspend fun write(call: MethodCall) {
        val granted = granted()
        val now = Instant.now()
        val version = now.toEpochMilli()
        val records = ArrayList<Record>()
        fun allowed(type: KClass<out Record>) = HealthPermission.getWritePermission(type) in granted

        if (allowed(StepsRecord::class)) for (row in call.argument<List<List<Number>>>("steps").orEmpty()) {
            val start = Instant.ofEpochMilli(row[0].toLong())
            val end = minOf(start.plusSeconds(3600), now)
            if (row[1].toLong() <= 0 || !start.isBefore(end)) continue
            records += StepsRecord(
                startTime = start, startZoneOffset = offset(start), endTime = end, endZoneOffset = offset(end),
                count = row[1].toLong(),
                metadata = Metadata.autoRecorded(clientRecordId = "steps-${row[0]}", clientRecordVersion = version, device = phone),
            )
        }
        if (allowed(ExerciseSessionRecord::class)) call.argument<Map<String, Any>>("workout")?.let { w ->
            val start = Instant.ofEpochMilli((w["start"] as Number).toLong())
            val end = Instant.ofEpochMilli((w["end"] as Number).toLong())
            if (start.isBefore(end)) records += ExerciseSessionRecord(
                startTime = start, startZoneOffset = offset(start), endTime = end, endZoneOffset = offset(end),
                metadata = Metadata.activelyRecorded(clientRecordId = "workout-${w["start"]}", clientRecordVersion = version, device = phone),
                exerciseType = when (w["type"]) {
                    "run" -> ExerciseSessionRecord.EXERCISE_TYPE_RUNNING
                    "hike" -> ExerciseSessionRecord.EXERCISE_TYPE_HIKING
                    "cycle" -> ExerciseSessionRecord.EXERCISE_TYPE_BIKING
                    else -> ExerciseSessionRecord.EXERCISE_TYPE_WALKING
                },
            )
        }
        if (allowed(WeightRecord::class)) call.argument<Number>("weight")?.let {
            records += WeightRecord(
                time = now, zoneOffset = offset(now), weight = Mass.kilograms(it.toDouble()),
                metadata = Metadata.manualEntry(clientRecordId = "weight-${now.atZone(ZoneId.systemDefault()).toLocalDate()}", clientRecordVersion = version),
            )
        }
        if (allowed(HydrationRecord::class)) call.argument<Number>("waterMl")?.let {
            val start = now.minusSeconds(60)
            records += HydrationRecord(
                startTime = start, startZoneOffset = offset(start), endTime = now, endZoneOffset = offset(now),
                volume = Volume.milliliters(it.toDouble()),
                metadata = Metadata.manualEntry(clientRecordId = "water-$version", clientRecordVersion = version),
            )
        }
        for (part in records.chunked(500)) client.insertRecords(part)
    }

    private companion object {
        const val REQUEST = 42
    }
}
