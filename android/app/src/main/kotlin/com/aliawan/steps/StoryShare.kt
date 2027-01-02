package com.aliawan.steps

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import androidx.core.graphics.drawable.toBitmap
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/** Lets other apps read the one picture that is being shared. */
class StoryFiles : FileProvider(R.xml.story_files)

/** Opens social apps with a picture, in their story editor where they offer it. */
class StoryShare(private val activity: Activity) {
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        val work: () -> Any? = when (call.method) {
            "options" -> { { mapOf("apps" to apps(), "save" to (Build.VERSION.SDK_INT >= 29)) } }
            "save" -> { { Build.VERSION.SDK_INT >= 29 && save(call.argument("png")!!, call.argument("name")!!) } }
            "send" -> {
                { write(call.argument("png")!!) }
            }
            else -> return result.notImplemented()
        }
        thread {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(if (it is Uri) open(call.argument("app")!!, it, call.argument("text")) else it) },
                    { result.error("story", it.message, null) },
                )
            }
        }
    }

    private fun apps(): List<Map<String, Any>> {
        val pm = activity.packageManager
        return APPS.filter { pm.queryIntentActivities(intent(it), 0).isNotEmpty() }.map {
            val info = pm.getApplicationInfo(it, 0)
            val png = ByteArrayOutputStream()
            pm.getApplicationIcon(info).toBitmap(144, 144).compress(Bitmap.CompressFormat.PNG, 100, png)
            mapOf("id" to it, "name" to pm.getApplicationLabel(info).toString(), "icon" to png.toByteArray())
        }
    }

    private fun write(png: ByteArray): Uri {
        val file = File(File(activity.cacheDir, "stories").apply { mkdirs() }, "steps.png")
        file.writeBytes(png)
        return FileProvider.getUriForFile(activity, "${activity.packageName}.stories", file)
    }

    private fun open(app: String, picture: Uri, text: String?): Boolean {
        val intent = intent(app).putExtra(Intent.EXTRA_STREAM, picture)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newRawUri(null, picture)
        if (text != null) intent.putExtra(Intent.EXTRA_TEXT, text)
        // Without its story editor, the app itself asks where the picture goes.
        for (target in listOf(editor(activity, app), null).distinct()) {
            try {
                activity.startActivity(Intent(intent).setComponent(target))
                return true
            } catch (_: ActivityNotFoundException) {
            } catch (_: SecurityException) {
            }
        }
        return false
    }

    @RequiresApi(29)
    private fun save(png: ByteArray, name: String): Boolean {
        val files = activity.contentResolver
        val row = files.insert(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Steps")
            },
        ) ?: return false
        try {
            files.openOutputStream(row)!!.use { it.write(png) }
        } catch (e: IOException) {
            files.delete(row, null, null)
            throw e
        }
        return true
    }

    companion object {
        /** Also listed under `queries` in the manifest. */
        val APPS = listOf(
            "com.instagram.android", "com.whatsapp", "com.facebook.katana", "com.snapchat.android",
        )

        private fun intent(app: String) = Intent(Intent.ACTION_SEND).setType("image/png").setPackage(app)

        /** The app's own entry for stories in the share sheet, or null. */
        fun editor(context: Context, app: String): ComponentName? =
            context.packageManager.queryIntentActivities(intent(app), PackageManager.MATCH_DEFAULT_ONLY)
                .map { it.activityInfo }
                .filter { it.exported && (it.name.contains("story", true) || it.name.contains("stories", true)) }
                .minByOrNull { it.name.length }
                ?.let { ComponentName(it.packageName, it.name) }
    }
}
