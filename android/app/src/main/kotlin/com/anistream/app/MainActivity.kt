package com.anistream.app

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.anistream.app/native"
    private var methodChannel: MethodChannel? = null
    private var pendingAuthLink: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        captureAuthLink(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractAuthLink(intent)
        if (link != null) {
            val ch = methodChannel
            if (ch != null) {
                ch.invokeMethod("onAuthCallback", link)
            } else {
                pendingAuthLink = link
            }
        }
    }

    private fun extractAuthLink(intent: Intent?): String? {
        val data = intent?.data ?: return null
        return if (data.scheme?.lowercase() == "com.anistream.app" &&
            data.host?.lowercase() == "login-callback"
        ) {
            data.toString()
        } else {
            null
        }
    }

    private fun captureAuthLink(intent: Intent?) {
        extractAuthLink(intent)?.let { pendingAuthLink = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register hardened ad-free video player PlatformView
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.anistream.app/player",
            AniPlayerViewFactory(flutterEngine.dartExecutor.binaryMessenger, this)
        )

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialAuthLink" -> {
                        val link = pendingAuthLink
                        pendingAuthLink = null
                        result.success(link)
                    }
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
                        if (url.isNullOrEmpty()) {
                            result.error("INVALID_URL", "Download URL khaali hai.", null)
                            return@setMethodCallHandler
                        }
                        val safeName = rawName.replace(Regex("[\\\\/:*?\"<>|]"), "_").ifBlank { "episode.mp4" }
                        try {
                            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                            val req = DownloadManager.Request(Uri.parse(url)).apply {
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
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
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
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            } catch (_: Exception) {}
                        }
                        result.success(null)
                    }
                    "getAppVersion" -> {
                        try {
                            @Suppress("DEPRECATION")
                            val info = packageManager.getPackageInfo(packageName, 0)
                            result.success(info.versionName ?: "2.4.0")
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
