package com.pj52.client

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONTokener

/**
 * 在真实 WebView 里完成每日签到（task apply → task draw）。
 *
 * 为什么不能只靠 Dio：52pojie 前面挂着 WAF，签到这类接口在纯 HTTP 请求上
 * 会返回 403 挑战页（"Please enable JavaScript and refresh the page"）。
 * WebView 会把挑战 JS 跑一遍、拿到 WAF cookie，之后的请求才是正常页面。
 * 所以 Dio 被拦时，走这里兜底，把 draw 页面的 HTML 回传给 Dart 解析。
 *
 * 登录态来源：Dart 侧从自己的 cookie jar 导出 Cookie（`name=value`），
 * 这里注进 CookieManager，避免 WebView 里那份旧 cookie 和 jar 不同步。
 */
@SuppressLint("SetJavaScriptEnabled")
class WebSignActivity : Activity() {

    private lateinit var webView: WebView
    private lateinit var statusText: TextView
    private val mainHandler = Handler(Looper.getMainLooper())

    /** 0 = apply（完成任务），1 = draw（领取奖励）。 */
    private var stage = 0

    /** 同一页面的重试次数（挑战页/空页）。 */
    private var retries = 0

    /** 防止重复回传：onPageFinished 可能触发多次。 */
    private var delivered = false

    private val inspectRunnable = Runnable { inspectPage() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.WHITE)
        }

        statusText = TextView(this).apply {
            text = "正在通过站点安全校验并签到…"
            textSize = 13f
            setTextColor(Color.parseColor("#334155"))
            gravity = Gravity.CENTER_VERTICAL
            setPadding(36, 30, 36, 30)
            setBackgroundColor(Color.parseColor("#F1F5F9"))
        }
        root.addView(
            statusText,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        )

        webView = WebView(this)
        root.addView(
            webView,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
        )
        setContentView(root)

        setupWebView()
        injectCookies()
        loadStage()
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
            // 与 WebLoginActivity 用同一份标准 Chrome 移动端 UA：
            // WAF 会核对 UA，换一份 UA 的话已拿到的挑战 cookie 可能不认。
            userAgentString = MOBILE_UA
        }

        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                // 挑战页的 JS 会自动刷新页面；稍等一下再取 DOM，
                // 避免拿到挑战页本身。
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

    private fun loadStage() {
        retries = 0
        statusText.text =
            if (stage == 0) "正在通过站点安全校验并签到…" else "正在领取签到奖励…"
        webView.loadUrl(if (stage == 0) APPLY_URL else DRAW_URL)
    }

    /** 取当前页面的 outerHTML，判断是挑战页还是最终页面。 */
    private fun inspectPage() {
        if (delivered) return
        webView.evaluateJavascript(
            "(function(){try{return document.documentElement ? document.documentElement.outerHTML : '';}catch(e){return '';}})()"
        ) { raw ->
            if (delivered) return@evaluateJavascript
            val html = decodeJsString(raw).orEmpty()
            if (html.isBlank() || isChallengePage(html)) {
                if (retries < MAX_RETRIES) {
                    retries++
                    // 挑战 cookie 已由页面 JS 写好，重新请求当前阶段 URL。
                    mainHandler.postDelayed({ loadStage() }, 1200)
                } else {
                    fail("站点安全校验未通过，请稍后重试")
                }
                return@evaluateJavascript
            }
            if (stage == 0) {
                // apply 页直接说「您需要先登录」就没必要继续了，交回 Dart 判。
                if (html.contains("您需要先登录")) {
                    finishWithHtml(html)
                    return@evaluateJavascript
                }
                // apply 处理完，接着领取奖励。
                stage = 1
                mainHandler.postDelayed({ loadStage() }, 400)
                return@evaluateJavascript
            }
            finishWithHtml(html)
        }
    }

    /** WAF 挑战页 / 错误页的特征：正文很短，带 JS 挑战或 403 字样。 */
    private fun isChallengePage(html: String): Boolean {
        val lower = html.lowercase()
        if (lower.contains("id=\"messagetext\"") || lower.contains("id='messagetext'")) {
            return false
        }
        if (lower.contains("please enable javascript")) return true
        if (lower.contains("wzws") || lower.contains("_waf")) return true
        if (lower.contains("<title>403") || lower.contains("403 forbidden")) return true
        // 极短且没有任何 Discuz 结构：多半是 WAF/错误页。
        return html.length < 1500 && !lower.contains("discuz")
    }

    /** evaluateJavascript 返回的是 JSON 字符串字面量，需要解码。 */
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

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        // 用户在签到过程中按返回：当成取消。
        fail("已取消签到")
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
        const val EXTRA_COOKIES = "pj52.extra.sign.cookies"
        const val EXTRA_HTML = "pj52.extra.sign.html"
        const val EXTRA_ERROR = "pj52.extra.sign.error"

        private const val MAX_RETRIES = 4

        private const val BASE_URL = "https://www.52pojie.cn/"
        private const val APPLY_URL = "https://www.52pojie.cn/home.php?mod=task&do=apply&id=2"
        private const val DRAW_URL = "https://www.52pojie.cn/home.php?mod=task&do=draw&id=2"

        /** 与 WebLoginActivity 保持一致的标准 Chrome 移动端 UA。 */
        private const val MOBILE_UA =
            "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
    }
}
