package com.aliawan.steps

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/** Installs an APK the app has downloaded and checked. */
class UpdateInstaller(private val activity: Activity) {
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "version" -> result.success(
                activity.packageManager.getPackageInfo(activity.packageName, 0).versionName,
            )
            "maker" -> result.success(Build.MANUFACTURER)
            "openSecurity" -> {
                activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
                result.success(null)
            }
            "told" -> { UpdateCheck.told(activity, call.arguments as String); result.success(null) }
            "allowed" -> result.success(activity.packageManager.canRequestPackageInstalls())
            "openPermission" -> {
                activity.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")),
                )
                result.success(null)
            }
            "folder" -> result.success(File(activity.cacheDir, "update").apply { mkdirs() }.path)
            "install" -> install(File(call.arguments as String), result)
            else -> result.notImplemented()
        }
    }

    /** Answers with a message if the update fails. If it works, the app is replaced. */
    private fun install(apk: File, result: MethodChannel.Result) {
        val context = activity.applicationContext
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java)
                            ?.let(activity::startActivity)
                        return
                    }
                    PackageInstaller.STATUS_SUCCESS -> result.success(null)
                    PackageInstaller.STATUS_FAILURE_ABORTED -> result.success("The update was cancelled.")
                    PackageInstaller.STATUS_FAILURE_STORAGE -> result.success("There is not enough free storage.")
                    PackageInstaller.STATUS_FAILURE_CONFLICT ->
                        result.success("This update is signed differently, so Android refused it.")
                    else -> result.success("Android could not install the update (code $status).")
                }
                context.unregisterReceiver(this)
            }
        }
        // Not exported: only this app's own PendingIntent may report a status.
        ContextCompat.registerReceiver(context, receiver, IntentFilter(ACTION), ContextCompat.RECEIVER_NOT_EXPORTED)
        thread {
            try {
                val installer = context.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
                    setAppPackageName(context.packageName)
                    // Skips the confirmation once the app has installed itself before.
                    if (Build.VERSION.SDK_INT >= 31) {
                        setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                    }
                }
                val id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    session.openWrite("steps.apk", 0, apk.length()).use { out ->
                        apk.inputStream().use { it.copyTo(out) }
                        session.fsync(out)
                    }
                    // The system adds the status to this intent, so it has to be mutable.
                    val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    val status = PendingIntent.getBroadcast(
                        context, id, Intent(ACTION).setPackage(context.packageName),
                        PendingIntent.FLAG_UPDATE_CURRENT or mutable,
                    )
                    session.commit(status.intentSender)
                }
            } catch (e: IOException) {
                activity.runOnUiThread {
                    context.unregisterReceiver(receiver)
                    result.success("The update could not be prepared: ${e.message}")
                }
            }
        }
    }

    private companion object {
        const val ACTION = "com.aliawan.steps.UPDATE_STATUS"
    }
}
