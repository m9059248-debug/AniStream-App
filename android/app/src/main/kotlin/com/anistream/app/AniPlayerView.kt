package com.anistream.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Color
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
        settings.allowContentAccess = true
        // Hard-block popup ad tabs & windows
        settings.javaScriptCanOpenWindowsAutomatically = false
        settings.setSupportMultipleWindows(false)
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE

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
                val host = url.host?.lowercase() ?: ""
                if (AD_HOST_KEYWORDS.any { host.contains(it) }) {
                    return true
                }
                // Block top-level hijack redirects outside the video player host
                if (req.isForMainFrame && allowedHost.isNotEmpty() && host != allowedHost && !host.endsWith(".$allowedHost")) {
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

    private fun loadStream(url: String) {
        val trimmed = url.trim()
        if (trimmed.isEmpty()) return
        val lower = trimmed.lowercase()
        allowedHost = try {
            android.net.Uri.parse(trimmed).host?.lowercase() ?: ""
        } catch (_: Exception) {
            ""
        }

        val isDirectVideo = lower.endsWith(".mp4") ||
            lower.contains(".mp4?") ||
            lower.endsWith(".m3u8") ||
            lower.contains(".m3u8?") ||
            lower.contains("workers.dev") ||
            lower.contains("onjrnm.vip")

        if (isDirectVideo) {
            val safeUrl = trimmed.replace("\"", "&quot;")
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
            webView.loadDataWithBaseURL(trimmed, html, "text/html", "utf-8", null)
        } else {
            val headers = mapOf("Referer" to "https://anistreamhindi.in/")
            webView.loadUrl(trimmed, headers)
        }
    }

    override fun getView(): View = container

    override fun dispose() {
        hideCustomView()
        webView.stopLoading()
        webView.loadUrl("about:blank")
        webView.destroy()
    }
}
