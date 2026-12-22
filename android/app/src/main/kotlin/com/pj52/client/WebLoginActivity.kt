package com.pj52.client

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView

/**
 * 原生网页登录窗口。
 *
 * 52pojie 把 Discuz 原生验证码换成了自建的 cdc_recaptcha 插件
 * （按 Google reCAPTCHA → hCaptcha → Cloudflare Turnstile 顺序探测），
 * 必须在真实浏览器环境里完成一次人机验证才能拿到 token。
 * 纯 HTTP 表单提交拿不到这个 token，所以登录只能走这里。
 *
 * 登录成功的判定不看 URL 也不解析 HTML，直接看 WebView 的 cookie 里
 * 有没有 `_auth` —— 这是 Discuz 唯一的登录态凭据，也是最可靠的信号。
 * 判定成功后把整条 Cookie 头回传给 Dart，由 Dart 写进自己的 cookie jar。
 */
class WebLoginActivity : Activity() {

    private lateinit var webView: WebView
    private lateinit var progress: ProgressBar
    private lateinit var hint: TextView

    /** 防止重复回传：判定成功后会关页面，onPageFinished 可能再来一次。 */
    private var delivered = false

    private val mainHandler = Handler(Looper.getMainLooper())

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.WHITE)
        }

        // 顶部提示条：告诉用户这里是在做真人在线登录，而不是随便打开个网页。
        hint = TextView(this).apply {
            text = "正在打开吾爱破解登录页…"
            textSize = 13f
            setTextColor(Color.parseColor("#334155"))
            gravity = Gravity.CENTER_VERTICAL
            setPadding(36, 30, 36, 30)
            setBackgroundColor(Color.parseColor("#F1F5F9"))
        }
        root.addView(
            hint,
            LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        )

        progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 100
            progress = 0
            // 细进度条，避免占掉一屏
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(3)
            )
        }
        root.addView(progress)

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
        webView.loadUrl(LOGIN_URL)
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    @SuppressLint("SetJavaScriptEnabled")
    private fun setupWebView() {
        val cookieManager = CookieManager.getInstance()
        cookieManager.setAcceptCookie(true)

        // recaptcha 的 challenge 跑在 google.com 的 iframe 里，必须允许第三方 cookie，
        // 否则验证组件永远转圈，用户根本没法完成验证。
        cookieManager.setAcceptThirdPartyCookies(webView, true)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true          // recaptcha 依赖 localStorage
            databaseEnabled = true
            loadWithOverviewMode = true
            useWideViewPort = true
            builtInZoomControls = true
            displayZoomControls = false
            cacheMode = WebSettings.LOAD_DEFAULT
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            // WebView 默认 UA 带 "; wv" 标记，部分风控会直接拒绝。
            // 换成标准 Chrome 移动端 UA，让站点把它当成普通手机浏览器。
            userAgentString = MOBILE_UA
        }

        webView.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                progress.visibility = ProgressBar.GONE
                if (url != null && isForumHost(url)) {
                    hint.text = "登录完成后会自动返回"
                }
                // cookie 落盘有极短的异步窗口，稍等一下再读，避免读空。
                mainHandler.postDelayed({ checkLoginCookie(url) }, 350)
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                val url = request?.url ?: return false
                val scheme = url.scheme ?: return false
                // 站点里可能出现 alipays:// / mqqapi:// 之类的唤起链接，
                // WebView 自己处理会直接报 ERR_UNKNOWN_URL_SCHEME，交给系统试试。
                if (scheme == "http" || scheme == "https") return false
                return try {
                    startActivity(Intent(Intent.ACTION_VIEW, url))
                    true
                } catch (_: Exception) {
                    true
                }
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                super.onProgressChanged(view, newProgress)
                if (newProgress >= 100) {
                    progress.visibility = ProgressBar.GONE
                } else {
                    progress.visibility = ProgressBar.VISIBLE
                    progress.progress = newProgress
                }
            }
        }
    }

    private fun isForumHost(url: String): Boolean {
        val host = try {
            Uri.parse(url).host ?: return false
        } catch (_: Exception) {
            return false
        }
        return host == "52pojie.cn" || host.endsWith(".52pojie.cn")
    }

    /** 只要 cookie 里出现 `_auth`，说明会话已经是登录态。 */
    private fun checkLoginCookie(url: String?) {
        if (delivered) return
        val target = url ?: return
        if (!isForumHost(target)) return

        val cookies = try {
            CookieManager.getInstance().getCookie(target)
        } catch (_: Exception) {
            null
        } ?: return

        val hasAuth = cookies.split(';').any { part ->
            val name = part.substringBefore('=', "").trim()
            val value = part.substringAfter('=', "").trim()
            name.endsWith("_auth") && value.isNotEmpty()
        }
        if (!hasAuth) return

        delivered = true
        hint.text = "登录成功，正在返回…"
        mainHandler.postDelayed({ finishWithCookies(cookies) }, 250)
    }

    private fun finishWithCookies(cookies: String) {
        if (isFinishing) return
        setResult(
            RESULT_OK,
            Intent().putExtra(EXTRA_COOKIES, cookies)
        )
        finish()
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (!delivered && this::webView.isInitialized && webView.canGoBack()) {
            webView.goBack()
            return
        }
        super.onBackPressed()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        if (this::webView.isInitialized) {
            // 从视图树摘掉再销毁，避免 WebView 泄漏持有 Activity。
            (webView.parent as? ViewGroup)?.removeView(webView)
            webView.stopLoading()
            webView.destroy()
        }
        super.onDestroy()
    }

    companion object {
        const val EXTRA_COOKIES = "pj52.extra.cookies"

        private const val LOGIN_URL =
            "https://www.52pojie.cn/member.php?mod=logging&action=login"

        /** 标准 Chrome 移动端 UA（不含 wv 标记）。 */
        private const val MOBILE_UA =
            "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
    }
}
