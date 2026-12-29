package com.aliawan.steps

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException

/**
 * Keeps one backup file up to date in a place the user picked in the system file
 * picker, such as Google Drive. The app never sees the account itself.
 */
class BackupFile(private val activity: Activity) {
    private val scope = MainScope()
    private val files = activity.applicationContext.contentResolver
    private var waiting: MethodChannel.Result? = null

    fun close() = scope.cancel()

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "choose" -> {
                if (waiting != null) return result.success(null)
                waiting = result
                @Suppress("DEPRECATION")
                activity.startActivityForResult(
                    Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/json")
                        .putExtra(Intent.EXTRA_TITLE, call.arguments as String),
                    REQUEST,
                )
            }
            "write" -> scope.launch {
                try {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val bytes = call.argument<String>("text")!!.toByteArray()
                    withContext(Dispatchers.IO) {
                        // "wt" also shortens the file when the new backup is smaller.
                        (files.openOutputStream(uri, "wt") ?: throw IOException("No access")).use { it.write(bytes) }
                    }
                    result.success(null)
                } catch (e: Exception) {
                    result.error("backup", e.message, null)
                }
            }
            "forget" -> {
                try {
                    files.releasePersistableUriPermission(Uri.parse(call.arguments as String), ACCESS)
                } catch (_: SecurityException) {
                    // Already gone.
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val answer = waiting
        waiting = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            answer?.success(null)
            return true
        }
        try {
            files.takePersistableUriPermission(uri, ACCESS)
            answer?.success(mapOf("uri" to uri.toString(), "place" to placeOf(uri)))
        } catch (e: SecurityException) {
            answer?.error("backup", e.message, null)
        }
        return true
    }

    /** The name of the app that holds the file, such as "Drive". */
    private fun placeOf(uri: Uri): String {
        val packages = activity.packageManager
        val authority = uri.authority.orEmpty()
        if (authority.startsWith("com.google.android.apps.docs")) return "Google Drive"
        if (authority.startsWith("com.android.")) return "this phone"
        return packages.resolveContentProvider(authority, 0)?.loadLabel(packages)?.toString() ?: "the chosen place"
    }

    private companion object {
        const val REQUEST = 43
        const val ACCESS = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    }
}
