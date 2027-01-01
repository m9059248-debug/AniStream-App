package com.anistream.app

import android.Manifest
import android.app.Activity
import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    companion object {
        const val PRIVATE_DOWNLOADS_DIR = "private_downloads"
        private const val SITE_BASE_URL = "https://anistreamhindi.in/"
        private const val PLAYER_UA =
            "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"
    }

    private val channelName = "com.anistream.app/native"
    private val pickImageRequestCode = 4201
    private val notifPermissionRequestCode = 4202
    private val maxImageBytes = 5 * 1024 * 1024 // 5 MB limit matching profile.js
    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingNotifPermResult: MethodChannel.Result? = null
    private var pendingNotificationPayload: Map<String, Any>? = null
    private var nativeChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val downloadExecutor = Executors.newFixedThreadPool(2)
    private val activeDownloads = ConcurrentHashMap<String, AtomicBoolean>()

    private fun extractNotificationPayload(intent: Intent?): Map<String, Any>? {
        val type = intent?.getStringExtra(AniNotificationHelper.EXTRA_NOTIF_TYPE) ?: return null
        if (type.isBlank()) return null
        val animeId = intent.getStringExtra(AniNotificationHelper.EXTRA_NOTIF_ANIME_ID) ?: ""
        val isFanDub = intent.getBooleanExtra(AniNotificationHelper.EXTRA_NOTIF_IS_FANDUB, false)
        intent.removeExtra(AniNotificationHelper.EXTRA_NOTIF_TYPE)
        intent.removeExtra(AniNotificationHelper.EXTRA_NOTIF_ANIME_ID)
        intent.removeExtra(AniNotificationHelper.EXTRA_NOTIF_IS_FANDUB)
        return mapOf(
            "type" to type,
            "animeId" to animeId,
            "isFanDub" to isFanDub
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractNotificationPayload(intent) ?: return
        pendingNotificationPayload = payload
        mainHandler.post {
            nativeChannel?.invokeMethod("notificationTapped", payload)
        }
    }

    private fun ensurePrivateDownloadsDir(): File {
        val dir = File(filesDir, PRIVATE_DOWNLOADS_DIR)
        if (!dir.exists()) {
            dir.mkdirs()
        }
        val nomedia = File(dir, ".nomedia")
        if (!nomedia.exists()) {
            try {
                nomedia.createNewFile()
            } catch (_: Exception) {}
        }
        return dir
    }

    private fun isInsidePrivateDir(file: File): Boolean {
        return try {
            val root = ensurePrivateDownloadsDir().canonicalPath + File.separator
            file.canonicalPath.startsWith(root)
        } catch (_: Exception) {
            false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AniNotificationHelper.ensureChannels(this)
        extractNotificationPayload(intent)?.let { pendingNotificationPayload = it }

        // Register hardened ad-free video player PlatformView
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.anistream.app/player",
            AniPlayerViewFactory(flutterEngine.dartExecutor.binaryMessenger, this)
        )

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        nativeChannel = channel
        channel.setMethodCallHandler { call, result ->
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
                    // Public DownloadManager used ONLY for APK app updates so users can install them.
                    val url = call.argument<String>("url")
                    val rawName = call.argument<String>("fileName") ?: "anistream_update.apk"
                    val parsedUri = if (!url.isNullOrEmpty()) Uri.parse(url) else null
                    val scheme = parsedUri?.scheme?.lowercase(Locale.ROOT) ?: ""
                    if (parsedUri == null || (scheme != "https" && scheme != "http")) {
                        result.error("INVALID_URL", "Invalid download URL.", null)
                        return@setMethodCallHandler
                    }
                    val safeName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_").ifBlank { "update.apk" }
                    try {
                        val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        val req = DownloadManager.Request(parsedUri).apply {
                            setTitle(safeName)
                            setDescription("Downloading from AniStream...")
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
                "downloadEpisodePrivate" -> {
                    val id = call.argument<String>("id")?.trim() ?: ""
                    val url = call.argument<String>("url")?.trim() ?: ""
                    val rawName = call.argument<String>("fileName")?.trim() ?: "episode.mp4"
                    handlePrivateEpisodeDownload(id, url, rawName, result)
                }
                "cancelPrivateDownload" -> {
                    val id = call.argument<String>("id")?.trim() ?: ""
                    activeDownloads[id]?.set(true)
                    result.success(null)
                }
                "deletePrivateFile" -> {
                    val path = call.argument<String>("filePath")?.trim() ?: ""
                    val target = if (path.isNotEmpty()) File(path) else null
                    val deleted = if (target != null && isInsidePrivateDir(target) && target.exists()) {
                        target.delete()
                    } else {
                        false
                    }
                    result.success(deleted)
                }
                "listPrivateFiles" -> {
                    val dir = ensurePrivateDownloadsDir()
                    val map = HashMap<String, Long>()
                    dir.listFiles()?.forEach { f ->
                        if (f.isFile && !f.name.startsWith(".") && !f.name.endsWith(".part")) {
                            map[f.canonicalPath] = f.length()
                        }
                    }
                    result.success(map)
                }
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (!url.isNullOrEmpty()) {
                        try {
                            val parsed = Uri.parse(url)
                            val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: ""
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
                        result.success(info.versionName ?: "4.0.0")
                    } catch (_: Throwable) {
                        result.success(null)
                    }
                }
                "hasNotificationPermission" -> {
                    result.success(AniNotificationHelper.hasNotificationPermission(this))
                }
                "requestNotificationPermission" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            val granted = ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                            if (granted) {
                                result.success(true)
                            } else if (pendingNotifPermResult != null) {
                                result.success(false)
                            } else {
                                pendingNotifPermResult = result
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    notifPermissionRequestCode
                                )
                            }
                        } else {
                            result.success(AniNotificationHelper.hasNotificationPermission(this))
                        }
                    } catch (_: Throwable) {
                        pendingNotifPermResult = null
                        result.success(false)
                    }
                }
                "showLocalNotification" -> {
                    try {
                        val id = call.argument<Int>("id") ?: (System.currentTimeMillis() and 0x7FFFFFFF).toInt()
                        val type = call.argument<String>("type") ?: "new_anime"
                        val title = call.argument<String>("title") ?: "AniStream"
                        val body = call.argument<String>("body") ?: ""
                        val animeId = call.argument<String>("animeId") ?: ""
                        val isFanDub = call.argument<Boolean>("isFanDub") ?: false
                        val shown = AniNotificationHelper.showNotification(
                            context = this,
                            id = id,
                            type = type,
                            title = title,
                            body = body,
                            animeId = animeId,
                            isFanDub = isFanDub
                        )
                        result.success(shown)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "scheduleNotificationChecks" -> {
                    try {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        AniNotificationHelper.schedulePeriodicChecks(this, enabled)
                    } catch (_: Throwable) {}
                    result.success(null)
                }
                "runBackgroundCheckNow" -> {
                    try {
                        AniNotificationHelper.runOneOffCheckNow(this)
                    } catch (_: Throwable) {}
                    result.success(true)
                }
                "consumePendingNotification" -> {
                    val payload = pendingNotificationPayload
                    pendingNotificationPayload = null
                    result.success(payload)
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

    private fun handlePrivateEpisodeDownload(
        id: String,
        url: String,
        rawName: String,
        result: MethodChannel.Result
    ) {
        if (id.isEmpty()) {
            result.error("INVALID_ID", "Missing download ID.", null)
            return
        }
        val parsed = try {
            Uri.parse(url)
        } catch (_: Exception) {
            null
        }
        val scheme = parsed?.scheme?.lowercase(Locale.ROOT) ?: ""
        if (parsed == null || (scheme != "https" && scheme != "http")) {
            result.error("INVALID_URL", "Invalid episode download URL.", null)
            return
        }
        if (activeDownloads.containsKey(id)) {
            result.error("ALREADY_DOWNLOADING", "This episode is already downloading.", null)
            return
        }

        val safeName = rawName
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .trim('_')
            .ifBlank { "episode_${System.currentTimeMillis()}.mp4" }

        val dir = ensurePrivateDownloadsDir()
        val destFile = File(dir, safeName)
        val partFile = File(dir, "$safeName.part")
        if (!isInsidePrivateDir(destFile) || !isInsidePrivateDir(partFile)) {
            result.error("INVALID_PATH", "Invalid private file path.", null)
            return
        }

        val cancelled = AtomicBoolean(false)
        activeDownloads[id] = cancelled
        // Acknowledge immediately so MethodChannel never blocks; updates stream via downloadProgress.
        result.success(destFile.canonicalPath)

        downloadExecutor.execute {
            var conn: HttpURLConnection? = null
            try {
                var currentUrl = url
                var redirects = 0
                while (redirects < 6) {
                    val u = URL(currentUrl)
                    val protocol = u.protocol.lowercase(Locale.ROOT)
                    if (protocol != "https" && protocol != "http") {
                        throw IllegalStateException("Unsupported URL scheme.")
                    }
                    val c = (u.openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        connectTimeout = 20_000
                        readTimeout = 30_000
                        requestMethod = "GET"
                        setRequestProperty("User-Agent", PLAYER_UA)
                        setRequestProperty("Referer", SITE_BASE_URL)
                    }
                    val code = c.responseCode
                    if (code in 300..399) {
                        val loc = c.getHeaderField("Location")
                        c.disconnect()
                        if (loc.isNullOrBlank()) {
                            throw IllegalStateException("Redirect missing target URL.")
                        }
                        currentUrl = URL(u, loc).toString()
                        redirects++
                        continue
                    }
                    conn = c
                    break
                }

                val activeConn = conn ?: throw IllegalStateException("Too many redirects.")
                val status = activeConn.responseCode
                if (status < 200 || status >= 300) {
                    throw IllegalStateException("Server returned HTTP $status.")
                }

                val contentType = (activeConn.contentType ?: "").lowercase(Locale.ROOT)
                if (contentType.contains("text/html") ||
                    contentType.contains("mpegurl") ||
                    contentType.contains("dash+xml") ||
                    contentType.contains("application/json")
                ) {
                    throw IllegalStateException(
                        "This server does not provide a direct downloadable video file. Try another server."
                    )
                }

                val totalBytes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    activeConn.contentLengthLong
                } else {
                    activeConn.contentLength.toLong()
                }

                var received = 0L
                var lastEmit = 0L
                if (partFile.exists()) partFile.delete()

                emitDownloadEvent(
                    id = id,
                    status = "downloading",
                    received = 0L,
                    total = totalBytes,
                    filePath = destFile.canonicalPath,
                    error = null
                )

                activeConn.inputStream.use { input ->
                    FileOutputStream(partFile).use { output ->
                        val buf = ByteArray(32 * 1024)
                        while (true) {
                            if (cancelled.get()) {
                                output.flush()
                                throw InterruptedException("Download cancelled.")
                            }
                            val read = input.read(buf)
                            if (read <= 0) break
                            output.write(buf, 0, read)
                            received += read
                            val now = System.currentTimeMillis()
                            if (now - lastEmit >= 250L) {
                                lastEmit = now
                                emitDownloadEvent(
                                    id = id,
                                    status = "downloading",
                                    received = received,
                                    total = totalBytes,
                                    filePath = destFile.canonicalPath,
                                    error = null
                                )
                            }
                        }
                        output.flush()
                    }
                }

                if (cancelled.get()) {
                    partFile.delete()
                    emitDownloadEvent(id, "cancelled", received, totalBytes, "", null)
                    return@execute
                }
                if (received < 10_240L) {
                    partFile.delete()
                    throw IllegalStateException("Downloaded file is too small or invalid.")
                }

                if (destFile.exists()) destFile.delete()
                if (!partFile.renameTo(destFile)) {
                    partFile.copyTo(destFile, overwrite = true)
                    partFile.delete()
                }

                emitDownloadEvent(
                    id = id,
                    status = "completed",
                    received = destFile.length(),
                    total = destFile.length(),
                    filePath = destFile.canonicalPath,
                    error = null
                )
            } catch (_: InterruptedException) {
                partFile.delete()
                emitDownloadEvent(id, "cancelled", 0L, -1L, "", null)
            } catch (e: Exception) {
                partFile.delete()
                emitDownloadEvent(
                    id = id,
                    status = "failed",
                    received = 0L,
                    total = -1L,
                    filePath = "",
                    error = e.message ?: "Download failed."
                )
            } finally {
                conn?.disconnect()
                activeDownloads.remove(id)
            }
        }
    }

    private fun emitDownloadEvent(
        id: String,
        status: String,
        received: Long,
        total: Long,
        filePath: String,
        error: String?
    ) {
        mainHandler.post {
            nativeChannel?.invokeMethod(
                "downloadProgress",
                mapOf(
                    "id" to id,
                    "status" to status,
                    "received" to received,
                    "total" to total,
                    "filePath" to filePath,
                    "error" to error
                )
            )
        }
    }

    private fun handlePickImage(result: MethodChannel.Result) {
        if (pendingImageResult != null) {
            result.error("PICKER_BUSY", "Gallery picker is already open.", null)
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
            result.error("PICKER_FAILED", e.message ?: "Could not open gallery.", null)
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
            callback.error("INVALID_TYPE", "Please select a valid image.", null)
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
                        callback.error("TOO_LARGE", "Image must be smaller than 5 MB.", null)
                        return
                    }
                    out.write(buf, 0, read)
                }
            } ?: run {
                callback.error("OPEN_FAILED", "Could not open image.", null)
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
            callback.error("READ_FAILED", e.message ?: "Could not read image.", null)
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

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notifPermissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifPermResult?.success(granted)
            pendingNotifPermResult = null
        }
    }

    override fun onDestroy() {
        activeDownloads.values.forEach { it.set(true) }
        downloadExecutor.shutdownNow()
        super.onDestroy()
    }
}
