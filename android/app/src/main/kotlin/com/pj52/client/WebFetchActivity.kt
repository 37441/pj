package com.pj52.client

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import org.json.JSONTokener

/**
 * 透明 WebView 抓页：给「Dio 被 52pojie 的 WAF 403 挑战页拦下」的接口兜底。
 *
 * 目前用于账号资料（`home.php?mod=space&uid=N`）—— Dio 拿到的是一张
 * "Please enable JavaScript and refresh the page" 挑战页，解析不出任何字段。
 * 这里把同一份 cookie 注入系统 WebView，让挑战 JS 跑一遍、拿到 WAF cookie，
 * 页面渲染完后把 outerHTML 原样回传给 Dart 解析。
 *
 * 窗口是透明主题 + 1x1 视图：用户几乎看不到它弹出。
 */
@SuppressLint("SetJavaScriptEnabled")
class WebFetchActivity : Activity() {

    private lateinit var webView: WebView
    private val mainHandler = Handler(Looper.getMainLooper())

    private var targetUrl = ""
    private var retries = 0
    private var delivered = false

    private val inspectRunnable = Runnable { inspectPage() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        targetUrl = intent.getStringExtra(EXTRA_URL).orEmpty()
        if (targetUrl.isBlank()) {
            fail("抓页地址为空")
            return
        }

        // 1x1 透明容器：WebView 需要挂进窗口才会真正执行 JS。
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
        }
        webView = WebView(this).apply {
            alpha = 0f
        }
        root.addView(webView, FrameLayout.LayoutParams(4, 4))
        setContentView(root, ViewGroup.LayoutParams(4, 4))

        setupWebView()
        injectCookies()
        webView.loadUrl(targetUrl)
    }

    private fun setupWebView() {
        val cookieManager = CookieManager.getInstance()
        cookieManager.setAcceptCookie(true)
        cookieManager.setAcceptThirdPartyCookies(webView, true)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            loadWithOverviewMode = true
            useWideViewPort = true
            cacheMode = WebSettings.LOAD_DEFAULT
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            // 与 WebLoginActivity / WebSignActivity 同一份 UA，WAF 认 UA。
            userAgentString = MOBILE_UA
        }

        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                mainHandler.removeCallbacks(inspectRunnable)
                mainHandler.postDelayed(inspectRunnable, 700)
            }
        }
    }

    private fun injectCookies() {
        val cookies = intent.getStringArrayListExtra(EXTRA_COOKIES).orEmpty()
        if (cookies.isEmpty()) return
        val manager = CookieManager.getInstance()
        for (raw in cookies) {
            if (raw.isBlank()) continue
            manager.setCookie(BASE_URL, "$raw; Domain=.52pojie.cn; Path=/")
        }
        manager.flush()
    }

    private fun inspectPage() {
        if (delivered) return
        webView.evaluateJavascript(HTML_JS) { raw ->
            if (delivered) return@evaluateJavascript
            val html = decodeJsString(raw).orEmpty()
            if (html.isBlank() || isChallengePage(html)) {
                if (retries < MAX_RETRIES) {
                    retries++
                    // 挑战 cookie 已由页面 JS 写好：重新请求目标地址。
                    mainHandler.postDelayed({ if (!delivered) webView.loadUrl(targetUrl) }, 1200)
                } else {
                    fail("站点安全校验未通过")
                }
                return@evaluateJavascript
            }
            finishWithHtml(html)
        }
    }

    private fun isChallengePage(html: String): Boolean {
        val lower = html.lowercase()
        if (lower.contains("please enable javascript")) return true
        if (lower.contains("wzws") || lower.contains("_waf")) return true
        if (lower.contains("<title>403") || lower.contains("403 forbidden")) return true
        // 极短且没有任何 Discuz 结构：多半是 WAF / 错误页。
        return html.length < 1500 && !lower.contains("discuz")
    }

    private fun decodeJsString(raw: String?): String? {
        if (raw == null || raw == "null") return null
        return try {
            JSONTokener(raw).nextValue() as? String
        } catch (_: Exception) {
            raw.trim('"')
        }
    }

    private fun finishWithHtml(html: String) {
        if (delivered) return
        delivered = true
        mainHandler.removeCallbacksAndMessages(null)
        setResult(RESULT_OK, Intent().putExtra(EXTRA_HTML, html))
        finish()
    }

    private fun fail(message: String) {
        if (delivered) return
        delivered = true
        mainHandler.removeCallbacksAndMessages(null)
        setResult(RESULT_CANCELED, Intent().putExtra(EXTRA_ERROR, message))
        finish()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        if (this::webView.isInitialized) {
            (webView.parent as? ViewGroup)?.removeView(webView)
            webView.stopLoading()
            webView.destroy()
        }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_URL = "pj52.extra.fetch.url"
        const val EXTRA_COOKIES = "pj52.extra.fetch.cookies"
        const val EXTRA_HTML = "pj52.extra.fetch.html"
        const val EXTRA_ERROR = "pj52.extra.fetch.error"

        private const val MAX_RETRIES = 4
        private const val BASE_URL = "https://www.52pojie.cn/"
        private const val MOBILE_UA =
            "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

        private const val HTML_JS =
            "(function(){try{return document.documentElement?document.documentElement.outerHTML:'';}catch(e){return '';}})()"
    }
}
