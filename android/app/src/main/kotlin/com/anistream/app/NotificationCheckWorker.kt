package com.anistream.app

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs

/**
 * Lightweight background worker that runs every 15 minutes when online.
 * 100% free — polls Supabase REST endpoints & GitHub Releases directly with zero paid backend.
 */
class NotificationCheckWorker(
    context: Context,
    params: WorkerParameters
) : Worker(context, params) {

    companion object {
        private const val SUPABASE_URL = "https://gmacsiymybvfcxydvkla.supabase.co"
        private const val SUPABASE_KEY = "sb_publishable_Li6BRvLN87cvF8zghHQCxw_STmBDeGF"
        private const val GITHUB_LATEST_URL =
            "https://api.github.com/repos/m9059248-debug/AniStream-App/releases/latest"
        private const val MAX_INBOX_ITEMS = 50
        private val REPLY_REGEX = Regex("""^\[reply:([^:\]]+):@([^\]]+)\]\s*(.*)$""", RegexOption.DOT_MATCHES_ALL)
    }

    private fun nowIso(): String {
        val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
        sdf.timeZone = TimeZone.getTimeZone("UTC")
        return sdf.format(Date())
    }

    private fun httpGet(url: String, headers: Map<String, String>): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 10_000
                readTimeout = 12_000
                requestMethod = "GET"
                headers.forEach { (k, v) -> setRequestProperty(k, v) }
            }
            val code = conn.responseCode
            if (code in 200..299) {
                conn.inputStream.bufferedReader().use { it.readText() }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun jsonArrayToSet(arr: JSONArray?): MutableSet<String> {
        val out = LinkedHashSet<String>()
        if (arr == null) return out
        for (i in 0 until arr.length()) {
            val v = arr.optString(i, "")
            if (v.isNotEmpty()) out.add(v)
        }
        return out
    }

    private fun setToJsonArray(set: Set<String>, maxItems: Int = 200): JSONArray {
        val list = if (set.size > maxItems) set.toList().takeLast(maxItems) else set.toList()
        val arr = JSONArray()
        list.forEach { arr.put(it) }
        return arr
    }

    override fun doWork(): Result {
        val prefs = applicationContext.getSharedPreferences(
            AniNotificationHelper.PREFS_NAME,
            Context.MODE_PRIVATE
        )

        val settingsJson = try {
            JSONObject(prefs.getString(AniNotificationHelper.KEY_SETTINGS, "{}") ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        val masterEnabled = settingsJson.optBoolean("enabled", true)
        if (!masterEnabled) return Result.success()

        val wantNewAnime = settingsJson.optBoolean("newAnime", true)
        val wantNewEpisodes = settingsJson.optBoolean("newEpisodes", true)
        val wantReplies = settingsJson.optBoolean("commentReplies", true)
        val wantUpdates = settingsJson.optBoolean("appUpdates", true)

        val seenJson = try {
            JSONObject(prefs.getString(AniNotificationHelper.KEY_SEEN, "{}") ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        val isSeeded = seenJson.optBoolean("seeded", false)
        val seenAnime = jsonArrayToSet(seenJson.optJSONArray("animeIds"))
        val seenEps = jsonArrayToSet(seenJson.optJSONArray("episodeKeys"))
        val seenFanDubAnime = jsonArrayToSet(seenJson.optJSONArray("fanDubAnimeIds"))
        val seenFanDubEps = jsonArrayToSet(seenJson.optJSONArray("fanDubEpKeys"))
        val seenReplies = jsonArrayToSet(seenJson.optJSONArray("replyIds"))
        val seenAdminReplies = jsonArrayToSet(seenJson.optJSONArray("adminReplyKeys"))
        var lastUpdateTag = seenJson.optString("lastUpdateTag", "")

        val inboxArr = try {
            JSONArray(prefs.getString(AniNotificationHelper.KEY_INBOX, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        val existingNotifIds = HashSet<String>()
        for (i in 0 until inboxArr.length()) {
            val id = inboxArr.optJSONObject(i)?.optString("id", "") ?: ""
            if (id.isNotEmpty()) existingNotifIds.add(id)
        }

        val newItems = mutableListOf<JSONObject>()
        val supaHeaders = mapOf(
            "apikey" to SUPABASE_KEY,
            "Accept" to "application/json"
        )

        fun pushItem(
            id: String,
            type: String,
            title: String,
            body: String,
            animeId: String = "",
            isFanDub: Boolean = false
        ) {
            if (existingNotifIds.contains(id)) return
            existingNotifIds.add(id)
            val obj = JSONObject().apply {
                put("id", id)
                put("type", type)
                put("title", title)
                put("body", body)
                put("anime_id", animeId)
                put("is_fan_dub", isFanDub)
                put("created_at", nowIso())
                put("read", false)
            }
            newItems.add(obj)
            AniNotificationHelper.showNotification(
                context = applicationContext,
                id = abs(id.hashCode()),
                type = type,
                title = title,
                body = body,
                animeId = animeId,
                isFanDub = isFanDub
            )
        }

        // 1. Check new Anime
        val animeRaw = httpGet(
            "$SUPABASE_URL/rest/v1/anime?select=anime_id,title,created_at&order=created_at.desc&limit=10",
            supaHeaders
        )
        val animeTitleById = HashMap<String, String>()
        if (animeRaw != null) {
            try {
                val arr = JSONArray(animeRaw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val aid = o.optString("anime_id", "")
                    val title = o.optString("title", "New Anime")
                    if (aid.isEmpty()) continue
                    animeTitleById[aid] = title
                    if (seenAnime.add(aid) && isSeeded && wantNewAnime) {
                        pushItem(
                            id = "anime_$aid",
                            type = "new_anime",
                            title = "New Anime Added",
                            body = "$title is now available to watch on AniStream!",
                            animeId = aid
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        // 2. Check new Fan Dub Anime
        val fdAnimeRaw = httpGet(
            "$SUPABASE_URL/rest/v1/fan_dub_anime?select=id,title,created_at&is_published=eq.true&order=created_at.desc&limit=10",
            supaHeaders
        )
        val fdTitleById = HashMap<String, String>()
        if (fdAnimeRaw != null) {
            try {
                val arr = JSONArray(fdAnimeRaw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val fid = o.optString("id", "")
                    val title = o.optString("title", "New Fan Dub")
                    if (fid.isEmpty()) continue
                    fdTitleById[fid] = title
                    if (seenFanDubAnime.add(fid) && isSeeded && wantNewAnime) {
                        pushItem(
                            id = "fandub_$fid",
                            type = "new_anime",
                            title = "New Fan Dub Added",
                            body = "$title is now streaming in Fan Dub!",
                            animeId = fid,
                            isFanDub = true
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        // 3. Check new Episodes (episodes + language_episodes)
        val epRaw = httpGet(
            "$SUPABASE_URL/rest/v1/episodes?select=id,anime_id,anime_title,episode_number,created_at&order=created_at.desc&limit=15",
            supaHeaders
        )
        if (epRaw != null) {
            try {
                val arr = JSONArray(epRaw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val aid = o.optString("anime_id", "")
                    val epNum = o.optInt("episode_number", 0)
                    if (aid.isEmpty() || epNum <= 0) continue
                    val epKey = "${aid}_ep$epNum"
                    val animeTitle = o.optString("anime_title", "").ifBlank {
                        animeTitleById[aid] ?: aid
                    }
                    if (seenEps.add(epKey) && isSeeded && wantNewEpisodes) {
                        pushItem(
                            id = "ep_$epKey",
                            type = "new_episode",
                            title = "New Episode Available",
                            body = "$animeTitle — Episode $epNum is now live!",
                            animeId = aid
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        val langEpRaw = httpGet(
            "$SUPABASE_URL/rest/v1/language_episodes?select=id,anime_id,anime_title,language,season_number,episode_number,created_at&order=created_at.desc&limit=15",
            supaHeaders
        )
        if (langEpRaw != null) {
            try {
                val arr = JSONArray(langEpRaw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val aid = o.optString("anime_id", "")
                    val epNum = o.optInt("episode_number", 0)
                    val season = o.optInt("season_number", 1)
                    val lang = o.optString("language", "")
                    if (aid.isEmpty() || epNum <= 0) continue
                    val epKey = "${aid}_s${season}_ep$epNum"
                    val animeTitle = o.optString("anime_title", "").ifBlank {
                        animeTitleById[aid] ?: aid
                    }
                    val label = if (season > 1) "S$season E$epNum" else "Episode $epNum"
                    val langSuffix = if (lang.isNotEmpty()) " ($lang)" else ""
                    if (seenEps.add(epKey) && isSeeded && wantNewEpisodes) {
                        pushItem(
                            id = "lep_$epKey",
                            type = "new_episode",
                            title = "New Episode Available",
                            body = "$animeTitle — $label$langSuffix is now live!",
                            animeId = aid
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        val fdEpRaw = httpGet(
            "$SUPABASE_URL/rest/v1/fan_dub_episodes?select=id,anime_id,episode_number,created_at&order=created_at.desc&limit=15",
            supaHeaders
        )
        if (fdEpRaw != null) {
            try {
                val arr = JSONArray(fdEpRaw)
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val aid = o.optString("anime_id", "")
                    val epNum = o.optInt("episode_number", 0)
                    if (aid.isEmpty() || epNum <= 0) continue
                    val key = "${aid}_ep$epNum"
                    val title = fdTitleById[aid] ?: "Fan Dub Anime"
                    if (seenFanDubEps.add(key) && isSeeded && wantNewEpisodes) {
                        pushItem(
                            id = "fdep_$key",
                            type = "new_episode",
                            title = "New Fan Dub Episode",
                            body = "$title — Episode $epNum is now live!",
                            animeId = aid,
                            isFanDub = true
                        )
                    }
                }
            } catch (_: Exception) {}
        }

        // 4. Check Comment Replies (only if signed in)
        val sessionRaw = prefs.getString(AniNotificationHelper.KEY_SESSION, null)
        if (!sessionRaw.isNullOrEmpty()) {
            try {
                val sessionObj = JSONObject(sessionRaw)
                val myUserId = sessionObj.optString("user_id", "")
                if (myUserId.isNotEmpty()) {
                    val commentsRaw = httpGet(
                        "$SUPABASE_URL/rest/v1/anime_comments?select=id,anime_id,user_id,user_name,comment_text,admin_reply,admin_replied_at,created_at&order=created_at.desc&limit=50",
                        supaHeaders
                    )
                    if (commentsRaw != null) {
                        val arr = JSONArray(commentsRaw)
                        val myCommentIds = HashSet<String>()
                        for (i in 0 until arr.length()) {
                            val o = arr.optJSONObject(i) ?: continue
                            if (o.optString("user_id", "") == myUserId) {
                                val cid = o.optString("id", "")
                                if (cid.isNotEmpty()) myCommentIds.add(cid)
                            }
                        }

                        for (i in 0 until arr.length()) {
                            val o = arr.optJSONObject(i) ?: continue
                            val cid = o.optString("id", "")
                            val aid = o.optString("anime_id", "")
                            val uid = o.optString("user_id", "")
                            val author = o.optString("user_name", "Someone")
                            val text = o.optString("comment_text", "")
                            val adminReply = o.optString("admin_reply", "").trim()
                            val adminAt = o.optString("admin_replied_at", "")

                            // Threaded user reply to one of my comments
                            val match = REPLY_REGEX.find(text)
                            if (match != null && uid != myUserId) {
                                val parentId = match.groupValues[1].trim()
                                val replyBody = match.groupValues[3].trim()
                                if (myCommentIds.contains(parentId) &&
                                    seenReplies.add(cid) &&
                                    isSeeded &&
                                    wantReplies
                                ) {
                                    pushItem(
                                        id = "reply_$cid",
                                        type = "comment_reply",
                                        title = "$author replied to your comment",
                                        body = replyBody.ifEmpty { "Tap to view the reply." },
                                        animeId = aid
                                    )
                                }
                            }

                            // Admin reply on one of my comments
                            if (uid == myUserId && adminReply.isNotEmpty()) {
                                val adminKey = "${cid}_$adminAt"
                                if (seenAdminReplies.add(adminKey) && isSeeded && wantReplies) {
                                    pushItem(
                                        id = "admin_reply_$adminKey",
                                        type = "comment_reply",
                                        title = "Admin replied to your comment",
                                        body = adminReply,
                                        animeId = aid
                                    )
                                }
                            }
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        // 5. Check App Updates (GitHub Releases)
        val releaseRaw = httpGet(
            GITHUB_LATEST_URL,
            mapOf(
                "Accept" to "application/vnd.github+json",
                "User-Agent" to "AniStream-App"
            )
        )
        if (releaseRaw != null) {
            try {
                val rel = JSONObject(releaseRaw)
                val tag = rel.optString("tag_name", "").trim()
                if (tag.isNotEmpty()) {
                    @Suppress("DEPRECATION")
                    val installed = try {
                        applicationContext.packageManager
                            .getPackageInfo(applicationContext.packageName, 0)
                            .versionName ?: "3.7.0"
                    } catch (_: Exception) {
                        "3.7.0"
                    }
                    if (AniNotificationHelper.compareSemver(tag, installed) > 0) {
                        if (tag != lastUpdateTag) {
                            lastUpdateTag = tag
                            if (wantUpdates) {
                                pushItem(
                                    id = "update_$tag",
                                    type = "app_update",
                                    title = "New Update Available: $tag",
                                    body = "Tap to download the latest AniStream APK ($tag)."
                                )
                            }
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        // Persist updated seen snapshot
        val updatedSeen = JSONObject().apply {
            put("seeded", true)
            put("animeIds", setToJsonArray(seenAnime, 250))
            put("episodeKeys", setToJsonArray(seenEps, 350))
            put("fanDubAnimeIds", setToJsonArray(seenFanDubAnime, 100))
            put("fanDubEpKeys", setToJsonArray(seenFanDubEps, 150))
            put("replyIds", setToJsonArray(seenReplies, 200))
            put("adminReplyKeys", setToJsonArray(seenAdminReplies, 200))
            put("lastUpdateTag", lastUpdateTag)
        }

        val editor = prefs.edit().putString(AniNotificationHelper.KEY_SEEN, updatedSeen.toString())

        if (newItems.isNotEmpty()) {
            val merged = JSONArray()
            newItems.forEach { merged.put(it) }
            for (i in 0 until inboxArr.length()) {
                if (merged.length() >= MAX_INBOX_ITEMS) break
                merged.put(inboxArr.get(i))
            }
            editor.putString(AniNotificationHelper.KEY_INBOX, merged.toString())
        }

        editor.apply()
        return Result.success()
    }
}
