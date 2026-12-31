package com.aliawan.steps

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/** Looks for a new version now and then while the app is closed, and says so once. */
class UpdateCheck : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        thread {
            try {
                tell(this, fetch())
            } catch (e: IOException) {
                Log.w("UpdateCheck", "No answer", e)
            } catch (e: JSONException) {
                Log.w("UpdateCheck", "Odd answer", e)
            }
            // The next round comes by itself.
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    private fun fetch(): String {
        val http = URL(SOURCE).openConnection() as HttpURLConnection
        http.connectTimeout = TIMEOUT_MS
        http.readTimeout = TIMEOUT_MS
        http.setRequestProperty("User-Agent", "Steps-app")
        return try {
            http.inputStream.bufferedReader().use { it.readText() }
        } finally {
            http.disconnect()
        }
    }

    companion object {
        /** Published with every version; see tool/release.sh. */
        private const val SOURCE = "https://github.com/ali-awan-7359/Steps/releases/latest/download/update.json"
        private const val CHANNEL = "updates"
        private const val ID = 7004
        private const val JOB = 7100
        private const val EVERY_MS = 12 * 3_600_000L
        private const val TIMEOUT_MS = 15_000

        fun schedule(context: Context) {
            val jobs = context.getSystemService(JobScheduler::class.java)
            // Setting it again would start the wait from the beginning.
            if (jobs.getPendingJob(JOB) != null) return
            jobs.schedule(
                JobInfo.Builder(JOB, ComponentName(context, UpdateCheck::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(EVERY_MS)
                    .setPersisted(true)
                    .build(),
            )
        }

        /** The user knows about [version], so it needs no notification. */
        fun told(context: Context, version: String) {
            StepStore.prefs(context).edit().putString("updateTold", version).apply()
            context.getSystemService(NotificationManager::class.java).cancel(ID)
        }

        /** Shows a notification if [answer] describes a version the user has not heard of. */
        fun tell(context: Context, answer: String) {
            val json = JSONObject(answer)
            val version = json.getString("tag_name").removePrefix("v")
            val installed = context.packageManager.getPackageInfo(context.packageName, 0).versionName.orEmpty()
            if (!isNewer(version, installed) || StepStore.prefs(context).getString("updateTold", null) == version) return
            told(context, version)
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL, "App updates", NotificationManager.IMPORTANCE_DEFAULT),
                )
            }
            val text = json.optString("body").trim().ifEmpty { "Open the app to update." }
            manager.notify(
                ID,
                NotificationCompat.Builder(context, CHANNEL)
                    .setSmallIcon(R.drawable.ic_steps)
                    .setContentTitle("Steps $version is ready")
                    .setContentText(text)
                    .setStyle(NotificationCompat.BigTextStyle().bigText("$text\n\nTap to update."))
                    .setContentIntent(StepService.openApp(context))
                    .setAutoCancel(true)
                    .build(),
            )
        }

        fun isNewer(a: String, b: String): Boolean {
            fun parts(v: String) = v.substringBefore('+').split('.').map { it.toIntOrNull() ?: 0 }
            val x = parts(a)
            val y = parts(b)
            for (i in 0 until 3) {
                val p = x.getOrElse(i) { 0 }
                val q = y.getOrElse(i) { 0 }
                if (p != q) return p > q
            }
            return false
        }
    }
}
