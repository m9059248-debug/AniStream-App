package com.anistream.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream
import java.io.File
import java.util.Locale

class AniPlayerViewFactory(
    private val messenger: BinaryMessenger,
    private val activity: Activity
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?> ?: emptyMap()
        val url = (params["url"] as? String) ?: ""
        return AniPlayerView(context, viewId, messenger, activity, url)
    }
}

@OptIn(UnstableApi::class)
class AniPlayerView(
    private val context: Context,
    viewId: Int,
    messenger: BinaryMessenger,
    private val activity: Activity,
    initialUrl: String
) : PlatformView {

    companion object {
        private const val SITE_BASE_URL = "https://anistreamhindi.in/"
        private val IFRAME_SRC_REGEX =
            Regex("""<iframe\b[^>]*\bsrc\s*=\s*["']([^"']+)["']""", RegexOption.IGNORE_CASE)

        private val PLAYER_MIRROR_HOSTS = setOf(
            "anistreamhindi.in",
            "abyssplayer.com",
            "player.abyssplayer.com",
            "mobomark2021.com",
            "short.ink",
            "short.icu"
        )

        private val EMBED_ONLY_HOSTS = listOf(
            "abyssplayer.com",
            "mobomark2021.com",
            "short.ink",
            "short.icu",
            "drive.google.com",
            "dood",
            "streamtape",
            "filemoon",
            "mega.nz",
            "streamwish"
        )

        private val AD_HOST_KEYWORDS = listOf(
            "decafeligiblyhad",
            "doubleclick",
            "googlesyndication",
            "googleadservices",
            "adservice.google",
            "popads",
            "popcash",
            "propellerads",
            "exoclick",
            "adsterra",
            "monetag",
            "adskeeper",
            "juicyads",
            "mgid",
            "clickadu",
            "hilltopads",
            "outbrain",
            "taboola",
            "histats",
            "onclickalgo",
            "onclickmax",
            "highperformanceformat",
            "effectivegatecpm",
            "alwingulla",
            "pushwoosh",
            "yllix",
            "adcash",
            "trafficjunky",
            "realsrv",
            "syndication.exdynsrv",
            "a-ads",
            "bet365",
            "1xbet",
            "melbet",
            "parimatch"
        )

        private val LANGUAGE_NAMES = mapOf(
            "hi" to "Hindi",
            "hin" to "Hindi",
            "en" to "English",
            "eng" to "English",
            "ja" to "Japanese",
            "jpn" to "Japanese",
            "jp" to "Japanese",
            "ta" to "Tamil",
            "tam" to "Tamil",
            "te" to "Telugu",
            "tel" to "Telugu",
            "ml" to "Malayalam",
            "mal" to "Malayalam",
            "kn" to "Kannada",
            "kan" to "Kannada",
            "bn" to "Bengali",
            "ben" to "Bengali",
            "ko" to "Korean",
            "kor" to "Korean",
            "zh" to "Chinese",
            "chi" to "Chinese",
            "zho" to "Chinese",
            "es" to "Spanish",
            "spa" to "Spanish",
            "fr" to "French",
            "fra" to "French",
            "fre" to "French",
            "de" to "German",
            "deu" to "German",
            "ger" to "German",
            "ru" to "Russian",
            "rus" to "Russian",
            "id" to "Indonesian",
            "ind" to "Indonesian"
        )
    }

    private val channel = MethodChannel(messenger, "com.anistream.app/player_$viewId")
    private val container = FrameLayout(context).apply {
        setBackgroundColor(Color.BLACK)
        layoutParams = ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private var webView: WebView? = null
    private var exoPlayer: ExoPlayer? = null
    private var playerView: PlayerView? = null
    private var customView: View? = null
    private var customViewCallback: WebChromeClient.CustomViewCallback? = null
    private var allowedHost: String = ""
    private var isFullscreen = false
    private var fellBackToWebView = false
    private var activeUrl = ""

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "selectAudioTrack" -> {
                    val groupIdx = call.argument<Int>("groupIndex") ?: -1
                    val trackIdx = call.argument<Int>("trackIndex") ?: -1
                    selectTrack(C.TRACK_TYPE_AUDIO, groupIdx, trackIdx)
                    result.success(null)
                }
                "selectSubtitleTrack" -> {
                    val groupIdx = call.argument<Int>("groupIndex") ?: -1
                    val trackIdx = call.argument<Int>("trackIndex") ?: -1
                    selectTrack(C.TRACK_TYPE_TEXT, groupIdx, trackIdx)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        loadStream(initialUrl)
    }

    private fun extractStreamUrl(input: String): String {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return ""
        val match = IFRAME_SRC_REGEX.find(trimmed)
        return match?.groupValues?.get(1)?.trim() ?: trimmed
    }

    private fun isDirectVideoUrl(url: String): Boolean {
        val lower = url.lowercase(Locale.ROOT)
        if (EMBED_ONLY_HOSTS.any { lower.contains(it) }) return false
        return lower.endsWith(".mp4") ||
            lower.contains(".mp4?") ||
            lower.endsWith(".mkv") ||
            lower.contains(".mkv?") ||
            lower.endsWith(".webm") ||
            lower.contains(".webm?") ||
            lower.endsWith(".ogg") ||
            lower.contains(".ogg?") ||
            lower.endsWith(".m3u8") ||
            lower.contains(".m3u8?") ||
            lower.endsWith(".mpd") ||
            lower.contains(".mpd?") ||
            lower.contains("/dl/") ||
            lower.contains("workers.dev") ||
            lower.contains("onjrnm.vip") ||
            lower.contains("onrender.com") ||
            lower.contains("herokuapp.com")
    }

    private fun isAllowedPrivateFile(uri: Uri): Boolean {
        val path = uri.path ?: return false
        return try {
            val root = File(context.filesDir, MainActivity.PRIVATE_DOWNLOADS_DIR).canonicalPath + File.separator
            val target = File(path).canonicalFile
            target.isFile && target.canonicalPath.startsWith(root)
        } catch (_: Exception) {
            false
        }
    }

    private fun loadStream(rawInput: String) {
        val streamUrl = extractStreamUrl(rawInput)
        if (streamUrl.isEmpty()) return
        val parsed = try {
            Uri.parse(streamUrl)
        } catch (_: Exception) {
            null
        } ?: return
        val scheme = parsed.scheme?.lowercase(Locale.ROOT) ?: ""

        if (scheme == "file") {
            if (!isAllowedPrivateFile(parsed)) return
            activeUrl = streamUrl
            allowedHost = ""
            startExoPlayer(streamUrl, isLocalFile = true)
            return
        }

        if (scheme != "https" && scheme != "http") return
        activeUrl = streamUrl
        allowedHost = parsed.host?.lowercase(Locale.ROOT) ?: ""

        if (isDirectVideoUrl(streamUrl)) {
            startExoPlayer(streamUrl, isLocalFile = false)
        } else {
            startWebView(streamUrl)
        }
    }

    // ---------- NATIVE EXOPLAYER (MULTI-AUDIO MKV / MP4 / HLS / DASH / OFFLINE) ----------

    private fun startExoPlayer(streamUrl: String, isLocalFile: Boolean = false) {
        releaseWebView()
        releaseExoPlayer()

        val httpFactory = DefaultHttpDataSource.Factory()
            .setUserAgent("Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36")
            .setAllowCrossProtocolRedirects(true)
            .setDefaultRequestProperties(mapOf("Referer" to SITE_BASE_URL))
            .setConnectTimeoutMs(15_000)
            .setReadTimeoutMs(20_000)

        val dataSourceFactory = DefaultDataSource.Factory(context, httpFactory)

        val player = ExoPlayer.Builder(context)
            .setMediaSourceFactory(DefaultMediaSourceFactory(dataSourceFactory))
            .build()
            .apply {
                setMediaItem(MediaItem.fromUri(streamUrl))
                playWhenReady = true
                addListener(object : Player.Listener {
                    override fun onTracksChanged(tracks: Tracks) {
                        notifyTracks(tracks)
                    }

                    override fun onPlayerError(error: PlaybackException) {
                        if (!isLocalFile && !fellBackToWebView) {
                            fellBackToWebView = true
                            activity.runOnUiThread {
                                startWebView(activeUrl)
                            }
                        }
                    }
                })
                prepare()
            }

        val view = PlayerView(context).apply {
            this.player = player
            setBackgroundColor(Color.BLACK)
            useController = true
            setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING)
            setFullscreenButtonClickListener { _ ->
                isFullscreen = !isFullscreen
                channel.invokeMethod("fullscreenChanged", isFullscreen)
            }
        }

        exoPlayer = player
        playerView = view
        container.removeAllViews()
        container.addView(
            view,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        channel.invokeMethod(
            "tracksChanged",
            mapOf(
                "engine" to "exoplayer",
                "audioTracks" to emptyList<Map<String, Any?>>(),
                "subtitleTracks" to emptyList<Map<String, Any?>>()
            )
        )
    }

    private fun friendlyTrackLabel(
        rawLabel: String?,
        rawLang: String?,
        fallbackIndex: Int,
        prefix: String
    ): String {
        val code = rawLang?.trim()?.lowercase(Locale.ROOT)?.substringBefore("-") ?: ""
        val mapped = LANGUAGE_NAMES[code] ?: if (code.isNotEmpty() && code != "und") {
            try {
                Locale(code).getDisplayLanguage(Locale.ENGLISH)
                    .replaceFirstChar { it.uppercase(Locale.ROOT) }
            } catch (_: Exception) {
                ""
            }
        } else {
            ""
        }
        val cleanLabel = rawLabel?.trim() ?: ""
        return when {
            cleanLabel.isNotEmpty() && mapped.isNotEmpty() &&
                !cleanLabel.contains(mapped, ignoreCase = true) -> "$mapped · $cleanLabel"
            cleanLabel.isNotEmpty() -> cleanLabel
            mapped.isNotEmpty() -> mapped
            else -> "$prefix ${fallbackIndex + 1}"
        }
    }

    private fun notifyTracks(tracks: Tracks) {
        val audioList = mutableListOf<Map<String, Any?>>()
        val subList = mutableListOf<Map<String, Any?>>()

        tracks.groups.forEachIndexed { groupIdx, group ->
            if (group.type == C.TRACK_TYPE_AUDIO) {
                for (i in 0 until group.length) {
                    if (!group.isTrackSupported(i)) continue
                    val format = group.getTrackFormat(i)
                    val label = friendlyTrackLabel(
                        format.label,
                        format.language,
                        audioList.size,
                        "Audio"
                    )
                    audioList.add(
                        mapOf(
                            "groupIndex" to groupIdx,
                            "trackIndex" to i,
                            "label" to label,
                            "language" to (format.language ?: ""),
                            "selected" to group.isTrackSelected(i)
                        )
                    )
                }
            } else if (group.type == C.TRACK_TYPE_TEXT) {
                for (i in 0 until group.length) {
                    if (!group.isTrackSupported(i)) continue
                    val format = group.getTrackFormat(i)
                    val label = friendlyTrackLabel(
                        format.label,
                        format.language,
                        subList.size,
                        "Sub"
                    )
                    subList.add(
                        mapOf(
                            "groupIndex" to groupIdx,
                            "trackIndex" to i,
                            "label" to label,
                            "language" to (format.language ?: ""),
                            "selected" to group.isTrackSelected(i)
                        )
                    )
                }
            }
        }

        channel.invokeMethod(
            "tracksChanged",
            mapOf(
                "engine" to "exoplayer",
                "audioTracks" to audioList,
                "subtitleTracks" to subList
            )
        )
    }

    private fun selectTrack(trackType: Int, groupIndex: Int, trackIndex: Int) {
        val player = exoPlayer ?: return
        val paramsBuilder = player.trackSelectionParameters.buildUpon()
        paramsBuilder.clearOverridesOfType(trackType)

        if (groupIndex < 0 || trackIndex < 0) {
            if (trackType == C.TRACK_TYPE_TEXT) {
                paramsBuilder.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
            }
        } else {
            val groups = player.currentTracks.groups
            if (groupIndex < groups.size) {
                val targetGroup = groups[groupIndex]
                if (targetGroup.type == trackType && trackIndex < targetGroup.length) {
                    paramsBuilder.setTrackTypeDisabled(trackType, false)
                    paramsBuilder.addOverride(
                        TrackSelectionOverride(
                            targetGroup.mediaTrackGroup,
                            listOf(trackIndex)
                        )
                    )
                }
            }
        }
        player.trackSelectionParameters = paramsBuilder.build()
    }

    // ---------- HARDENED AD-BLOCKING WEBVIEW (ABYSSPLAYER IFRAME) ----------

    @SuppressLint("SetJavaScriptEnabled")
    private fun startWebView(streamUrl: String) {
        releaseExoPlayer()
        releaseWebView()

        val wv = WebView(context).apply {
            setBackgroundColor(Color.BLACK)
        }
        val settings = wv.settings
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        @Suppress("DEPRECATION")
        settings.databaseEnabled = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.loadWithOverviewMode = true
        settings.useWideViewPort = true
        settings.allowFileAccess = false
        settings.allowContentAccess = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            settings.safeBrowsingEnabled = true
        }
        // Hard-block popup ad tabs & windows
        settings.javaScriptCanOpenWindowsAutomatically = false
        settings.setSupportMultipleWindows(false)
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW

        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(wv, true)

        wv.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                view: WebView?,
                request: WebResourceRequest?
            ): WebResourceResponse? {
                val host = request?.url?.host?.lowercase(Locale.ROOT) ?: return null
                if (AD_HOST_KEYWORDS.any { host.contains(it) }) {
                    return WebResourceResponse(
                        "text/plain",
                        "utf-8",
                        204,
                        "Blocked",
                        emptyMap(),
                        ByteArrayInputStream(ByteArray(0))
                    )
                }
                return super.shouldInterceptRequest(view, request)
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                val req = request ?: return true
                val url = req.url ?: return true
                val scheme = url.scheme?.lowercase(Locale.ROOT) ?: ""
                if (scheme != "https" && scheme != "http") {
                    return true
                }
                val host = url.host?.lowercase(Locale.ROOT) ?: ""
                if (AD_HOST_KEYWORDS.any { host.contains(it) }) {
                    return true
                }
                val isAllowedMirror = PLAYER_MIRROR_HOSTS.any {
                    host == it || host.endsWith(".$it")
                }
                val isPrimaryHost = allowedHost.isNotEmpty() &&
                    (host == allowedHost || host.endsWith(".$allowedHost"))

                // Block top-level ad hijack redirects outside player/mirror hosts
                if (req.isForMainFrame && !isAllowedMirror && !isPrimaryHost) {
                    return true
                }
                return false
            }
        }

        wv.webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View?, callback: CustomViewCallback?) {
                if (view == null) return
                if (customView != null) {
                    callback?.onCustomViewHidden()
                    return
                }
                customView = view
                customViewCallback = callback
                val decor = activity.window.decorView as FrameLayout
                decor.addView(
                    view,
                    FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT
                    )
                )
                channel.invokeMethod("fullscreenChanged", true)
            }

            override fun onHideCustomView() {
                hideCustomView()
            }
        }

        webView = wv
        container.removeAllViews()
        container.addView(
            wv,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        val lower = streamUrl.lowercase(Locale.ROOT)
        val safeUrl = escapeHtmlAttr(streamUrl)
        val isAbyssFamily = lower.contains("abyssplayer.com") ||
            lower.contains("short.ink") ||
            lower.contains("short.icu") ||
            lower.contains("mobomark2021.com")

        val replaceDomainScript = if (isAbyssFamily) {
            """
            <script>
              (function(){
                const ORIGINS = ["https://abyssplayer.com", "https://mobomark2021.com"];
                const PATTERN = /(^|\.)(short\.ink|short\.icu|abyssplayer\.com)$/i;
                const STORAGE_KEY = "player:lastWorkingOrigin";
                async function probe(origin){
                  const c = new AbortController();
                  const t = setTimeout(() => c.abort(), 3500);
                  try {
                    await fetch(origin + "/", {method:"HEAD", mode:"no-cors", cache:"no-store", signal:c.signal});
                    return true;
                  } catch(_) { return false; }
                  finally { clearTimeout(t); }
                }
                async function run(){
                  const iframe = document.getElementById("ani-player-frame");
                  if (!iframe) return;
                  let order = ORIGINS.slice();
                  try {
                    const last = localStorage.getItem(STORAGE_KEY);
                    if (last && ORIGINS.includes(last)) {
                      order = [last, ...ORIGINS.filter(o => o !== last)];
                    }
                  } catch(_) {}
                  for (const origin of order) {
                    if (await probe(origin)) {
                      try { localStorage.setItem(STORAGE_KEY, origin); } catch(_) {}
                      try {
                        const u = new URL(iframe.src);
                        if (PATTERN.test(u.hostname)) {
                          const target = new URL(origin);
                          if (u.host !== target.host) {
                            u.protocol = target.protocol;
                            u.host = target.host;
                            iframe.src = u.toString();
                          }
                        }
                      } catch(_) {}
                      return;
                    }
                  }
                }
                window.addEventListener("load", run);
              })();
            </script>
            """.trimIndent()
        } else {
            ""
        }

        val iframeHtml = """
            <!doctype html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
              <style>
                html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden}
                iframe{width:100%;height:100%;border:0;display:block;background:#000}
              </style>
            </head>
            <body>
              <iframe
                id="ani-player-frame"
                width="640"
                height="360"
                src="$safeUrl"
                title="AniStream video player"
                frameborder="0"
                scrolling="0"
                allowfullscreen
                allow="autoplay; fullscreen; picture-in-picture; encrypted-media"></iframe>
              $replaceDomainScript
            </body>
            </html>
        """.trimIndent()

        wv.loadDataWithBaseURL(SITE_BASE_URL, iframeHtml, "text/html", "utf-8", null)
        channel.invokeMethod(
            "tracksChanged",
            mapOf(
                "engine" to "iframe",
                "audioTracks" to emptyList<Map<String, Any?>>(),
                "subtitleTracks" to emptyList<Map<String, Any?>>()
            )
        )
    }

    private fun escapeHtmlAttr(value: String): String {
        return value
            .replace("&", "&amp;")
            .replace("\"", "&quot;")
            .replace("<", "&lt;")
            .replace(">", "&gt;")
    }

    private fun hideCustomView() {
        val view = customView ?: return
        val decor = activity.window.decorView as FrameLayout
        decor.removeView(view)
        customView = null
        customViewCallback?.onCustomViewHidden()
        customViewCallback = null
        channel.invokeMethod("fullscreenChanged", false)
    }

    private fun releaseExoPlayer() {
        playerView?.player = null
        playerView = null
        exoPlayer?.release()
        exoPlayer = null
    }

    private fun releaseWebView() {
        hideCustomView()
        webView?.let { wv ->
            wv.stopLoading()
            wv.loadUrl("about:blank")
            wv.removeAllViews()
            wv.destroy()
        }
        webView = null
    }

    override fun getView(): View = container

    override fun dispose() {
        channel.setMethodCallHandler(null)
        releaseExoPlayer()
        releaseWebView()
    }
}
