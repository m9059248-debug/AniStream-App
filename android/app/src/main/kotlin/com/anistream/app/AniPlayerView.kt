package com.anistream.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.net.Uri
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
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream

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

class AniPlayerView(
    context: Context,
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

        private val AD_HOST_KEYWORDS = listOf(
            "abscloud",
            "asiafilm",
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
            "acscdn",
            "a-ads",
            "bet365",
            "1xbet",
            "melbet",
            "parimatch",
            "yandex"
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
    private val webView = WebView(context)
    private var customView: View? = null
    private var customViewCallback: WebChromeClient.CustomViewCallback? = null
    private var allowedHost: String = ""

    init {
        setupWebView()
        container.addView(
            webView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )
        loadStream(initialUrl)
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun setupWebView() {
        webView.setBackgroundColor(Color.BLACK)
        val settings = webView.settings
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.loadWithOverviewMode = true
        settings.useWideViewPort = true
        settings.allowFileAccess = false
        settings.allowContentAccess = false
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            settings.safeBrowsingEnabled = true
        }
        // Hard-block popup ad tabs & windows
        settings.javaScriptCanOpenWindowsAutomatically = false
        settings.setSupportMultipleWindows(false)
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW

        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(webView, true)

        webView.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                view: WebView?,
                request: WebResourceRequest?
            ): WebResourceResponse? {
                val host = request?.url?.host?.lowercase() ?: return null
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
                val scheme = url.scheme?.lowercase() ?: ""
                if (scheme != "https" && scheme != "http") {
                    return true
                }
                val host = url.host?.lowercase() ?: ""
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

        webView.webChromeClient = object : WebChromeClient() {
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

    private fun extractStreamUrl(input: String): String {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return ""
        val match = IFRAME_SRC_REGEX.find(trimmed)
        return match?.groupValues?.get(1)?.trim() ?: trimmed
    }

    private fun escapeHtmlAttr(value: String): String {
        return value
            .replace("&", "&amp;")
            .replace("\"", "&quot;")
            .replace("<", "&lt;")
            .replace(">", "&gt;")
    }

    private fun loadStream(rawInput: String) {
        val streamUrl = extractStreamUrl(rawInput)
        if (streamUrl.isEmpty()) return
        val lower = streamUrl.lowercase()
        val parsed = try {
            Uri.parse(streamUrl)
        } catch (_: Exception) {
            null
        }
        val scheme = parsed?.scheme?.lowercase() ?: ""
        if (scheme != "https" && scheme != "http") return
        allowedHost = parsed?.host?.lowercase() ?: ""

        val isDirectVideo = lower.endsWith(".mp4") ||
            lower.contains(".mp4?") ||
            lower.endsWith(".m3u8") ||
            lower.contains(".m3u8?") ||
            lower.contains("workers.dev") ||
            lower.contains("onjrnm.vip")

        if (isDirectVideo) {
            val safeUrl = escapeHtmlAttr(streamUrl)
            val html = """
                <!doctype html>
                <html>
                <head>
                  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
                  <style>
                    html,body{margin:0;padding:0;width:100%;height:100%;background:#000;overflow:hidden;display:flex;align-items:center;justify-content:center}
                    video{width:100%;height:100%;background:#000;object-fit:contain}
                  </style>
                </head>
                <body>
                  <video src="$safeUrl" controls autoplay playsinline controlsList="nodownload"></video>
                </body>
                </html>
            """.trimIndent()
            webView.loadDataWithBaseURL(streamUrl, html, "text/html", "utf-8", null)
            return
        }

        // Embed player shell matching player.html (AbyssPlayer / Hydrax iframe)
        // with automatic mirror-domain fallback (abyssplayer.com <-> mobomark2021.com)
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

        webView.loadDataWithBaseURL(SITE_BASE_URL, iframeHtml, "text/html", "utf-8", null)
    }

    override fun getView(): View = container

    override fun dispose() {
        hideCustomView()
        webView.stopLoading()
        webView.loadUrl("about:blank")
        webView.removeAllViews()
        webView.destroy()
    }
}
