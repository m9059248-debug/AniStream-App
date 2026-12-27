package com.anistream.app

import android.app.Activity
import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.OpenableColumns
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "com.anistream.app/native"
    private val pickImageRequestCode = 4201
    private val maxImageBytes = 5 * 1024 * 1024 // 5 MB limit matching profile.js
    private var pendingImageResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register hardened ad-free video player PlatformView
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.anistream.app/player",
            AniPlayerViewFactory(flutterEngine.dartExecutor.binaryMessenger, this)
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickImage" -> handlePickImage(result)
                    "readPref" -> {
                        val key = call.argument<String>("key")
                        if (key == null) {
                            result.success(null)
                        } else {
                            val prefs = getSharedPreferences("anistream_prefs", Context.MODE_PRIVATE)
                            result.success(prefs.getString(key, null))
                        }
                    }
                    "writePref" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key != null && value != null) {
                            val prefs = getSharedPreferences("anistream_prefs", Context.MODE_PRIVATE)
                            prefs.edit().putString(key, value).apply()
                        }
                        result.success(null)
                    }
                    "removePref" -> {
                        val key = call.argument<String>("key")
                        if (key != null) {
                            val prefs = getSharedPreferences("anistream_prefs", Context.MODE_PRIVATE)
                            prefs.edit().remove(key).apply()
                        }
                        result.success(null)
                    }
                    "downloadFile" -> {
                        val url = call.argument<String>("url")
                        val rawName = call.argument<String>("fileName") ?: "anistream_episode.mp4"
                        val parsedUri = if (!url.isNullOrEmpty()) Uri.parse(url) else null
                        val scheme = parsedUri?.scheme?.lowercase() ?: ""
                        if (parsedUri == null || (scheme != "https" && scheme != "http")) {
                            result.error("INVALID_URL", "Download URL valid nahi hai.", null)
                            return@setMethodCallHandler
                        }
                        val safeName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_").ifBlank { "episode.mp4" }
                        try {
                            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                            val req = DownloadManager.Request(parsedUri).apply {
                                setTitle(safeName)
                                setDescription("AniStream se download ho raha hai...")
                                setNotificationVisibility(
                                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                                )
                                setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, safeName)
                                setAllowedOverMetered(true)
                                setAllowedOverRoaming(true)
                            }
                            dm.enqueue(req)
                            result.success("enqueued")
                        } catch (_: Exception) {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, parsedUri))
                                result.success("browser")
                            } catch (e: Exception) {
                                result.error("DL_FAILED", e.message, null)
                            }
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (!url.isNullOrEmpty()) {
                            try {
                                val parsed = Uri.parse(url)
                                val scheme = parsed.scheme?.lowercase() ?: ""
                                if (scheme == "https" || scheme == "http" || scheme == "mailto") {
                                    startActivity(Intent(Intent.ACTION_VIEW, parsed))
                                }
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "getAppVersion" -> {
                        try {
                            @Suppress("DEPRECATION")
                            val info = packageManager.getPackageInfo(packageName, 0)
                            result.success(info.versionName ?: "3.3.0")
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }
                    "setFullscreenMode" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        setFullscreen(enabled)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun handlePickImage(result: MethodChannel.Result) {
        if (pendingImageResult != null) {
            result.error("PICKER_BUSY", "Gallery pehle se khuli hai.", null)
            return
        }
        pendingImageResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivityForResult(intent, pickImageRequestCode)
        } catch (e: Exception) {
            pendingImageResult = null
            result.error("PICKER_FAILED", e.message ?: "Gallery nahi khuli.", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickImageRequestCode) return
        val callback = pendingImageResult ?: return
        pendingImageResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }
        val uri = data.data!!
        var fileName = "image.jpg"
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0 && !cursor.isNull(idx)) {
                            fileName = cursor.getString(idx)
                        }
                    }
                }
        } catch (_: Exception) {}

        val mimeType = contentResolver.getType(uri) ?: "image/jpeg"
        if (!mimeType.startsWith("image/")) {
            callback.error("INVALID_TYPE", "Valid image select karein.", null)
            return
        }

        try {
            val out = ByteArrayOutputStream()
            var total = 0
            contentResolver.openInputStream(uri)?.use { input ->
                val buf = ByteArray(16 * 1024)
                while (true) {
                    val read = input.read(buf)
                    if (read <= 0) break
                    total += read
                    if (total > maxImageBytes) {
                        callback.error("TOO_LARGE", "Image 5 MB se chhoti honi chahiye.", null)
                        return
                    }
                    out.write(buf, 0, read)
                }
            } ?: run {
                callback.error("OPEN_FAILED", "Image open nahi hui.", null)
                return
            }
            callback.success(
                mapOf(
                    "name" to fileName,
                    "mimeType" to mimeType,
                    "bytes" to out.toByteArray()
                )
            )
        } catch (e: Exception) {
            callback.error("READ_FAILED", e.message ?: "Image read nahi hui.", null)
        }
    }

    private fun setFullscreen(enabled: Boolean) {
        if (enabled) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = window.insetsController ?: return
            if (enabled) {
                controller.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            } else {
                controller.show(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = if (enabled) {
                (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_FULLSCREEN)
            } else {
                View.SYSTEM_UI_FLAG_VISIBLE
            }
        }
    }
}
