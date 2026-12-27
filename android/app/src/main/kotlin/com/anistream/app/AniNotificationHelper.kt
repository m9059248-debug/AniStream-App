package com.anistream.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.concurrent.TimeUnit

object AniNotificationHelper {
    const val PREFS_NAME = "anistream_prefs"
    const val CHANNEL_CONTENT = "anistream_content"
    const val CHANNEL_REPLIES = "anistream_replies"
    const val CHANNEL_UPDATES = "anistream_updates"

    const val EXTRA_NOTIF_TYPE = "anistream_notif_type"
    const val EXTRA_NOTIF_ANIME_ID = "anistream_notif_anime_id"
    const val EXTRA_NOTIF_IS_FANDUB = "anistream_notif_is_fandub"

    private const val WORK_NAME = "anistream_periodic_notif_check"

    const val KEY_SETTINGS = "anistream_notif_settings_v1"
    const val KEY_SEEN = "anistream_notif_seen_v1"
    const val KEY_INBOX = "anistream_notif_inbox_v1"
    const val KEY_SESSION = "anistream_session_v2"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val contentChannel = NotificationChannel(
            CHANNEL_CONTENT,
            "New Anime & Episodes",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Alerts when a new anime or episode is added to AniStream."
        }

        val replyChannel = NotificationChannel(
            CHANNEL_REPLIES,
            "Comment Replies",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Alerts when someone replies to your comments."
        }

        val updateChannel = NotificationChannel(
            CHANNEL_UPDATES,
            "App Updates",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Alerts when a new version of AniStream is available."
        }

        nm.createNotificationChannel(contentChannel)
        nm.createNotificationChannel(replyChannel)
        nm.createNotificationChannel(updateChannel)
    }

    fun hasNotificationPermission(context: Context): Boolean {
        val managerEnabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
        if (!managerEnabled) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    fun channelForType(type: String): String {
        return when (type) {
            "comment_reply" -> CHANNEL_REPLIES
            "app_update" -> CHANNEL_UPDATES
            else -> CHANNEL_CONTENT
        }
    }

    fun showNotification(
        context: Context,
        id: Int,
        type: String,
        title: String,
        body: String,
        animeId: String = "",
        isFanDub: Boolean = false
    ): Boolean {
        ensureChannels(context)
        if (!hasNotificationPermission(context)) return false

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_NOTIF_TYPE, type)
            putExtra(EXTRA_NOTIF_ANIME_ID, animeId)
            putExtra(EXTRA_NOTIF_IS_FANDUB, isFanDub)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pendingIntent = PendingIntent.getActivity(context, id, intent, piFlags)

        val channelId = channelForType(type)
        val priority = if (type == "app_update") {
            NotificationCompat.PRIORITY_DEFAULT
        } else {
            NotificationCompat.PRIORITY_HIGH
        }

        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(priority)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        return try {
            NotificationManagerCompat.from(context).notify(id, notification)
            true
        } catch (_: SecurityException) {
            false
        }
    }

    fun schedulePeriodicChecks(context: Context, enabled: Boolean) {
        val wm = WorkManager.getInstance(context.applicationContext)
        if (!enabled) {
            wm.cancelUniqueWork(WORK_NAME)
            return
        }
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()
        val request = PeriodicWorkRequestBuilder<NotificationCheckWorker>(
            15,
            TimeUnit.MINUTES
        )
            .setConstraints(constraints)
            .build()
        wm.enqueueUniquePeriodicWork(
            WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            request
        )
    }

    fun compareSemver(a: String, b: String): Int {
        fun parse(raw: String): IntArray {
            val cleaned = raw.trim()
                .removePrefix("v")
                .removePrefix("V")
                .substringBefore("+")
                .substringBefore("-")
            val parts = cleaned.split(".")
            return IntArray(3) { i ->
                if (i < parts.size) parts[i].trim().toIntOrNull() ?: 0 else 0
            }
        }
        val pa = parse(a)
        val pb = parse(b)
        for (i in 0..2) {
            if (pa[i] != pb[i]) return pa[i].compareTo(pb[i])
        }
        return 0
    }
}
