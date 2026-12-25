package com.pj52.client

import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputFilter
import android.text.InputType
import android.util.Base64
import android.view.Gravity
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONObject
import org.json.JSONTokener

/**
 * 手动签到：后台 WebView 打开站点签到页（task apply），把页面里的
 * 4 位数字验证码截出来，弹窗让用户填写，点「确定」后直接把输入值写回
 * 页面上的 seccode 输入框并提交表单，站点处理完把提示页 HTML 回传 Dart。
 *
 * 为什么必须走 WebView：52pojie 前面挂着 WAF，签到接口在纯 HTTP 请求上
 * 会返回 403 挑战页（"Please enable JavaScript and refresh the page"）。
 * WebView 会把挑战 JS 跑一遍、拿到 WAF cookie，之后的才是正常页面。
 *
 * 流程：
 * 1. 加载 APPLY_URL → 通过 WAF 挑战 → 页面带 seccode 验证码图片；
 * 2. 从 DOM 抠出验证码图（canvas → dataURL）和中继字段，弹窗显示图片 + 4 位输入框；
 * 3. 用户填完点「确定」→ JS 写值 + 提交表单；
 * 4. 提交后的页面：验证码错误 → 重新加载 apply 换新图；「恭喜」→ 自动去 DRAW_URL 领奖；
 * 5. 拿到提示页 HTML → 回传 Dart 交给 AccountParser.parseSignResult 判定。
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

    /** 验证码图片还在加载时的轮询次数。 */
    private var captchaPolls = 0

    /** 验证码弹窗展示中：暂停页面巡检，等用户输入。 */
    private var waitingCaptcha = false

    /** 防止重复回传：onPageFinished 可能触发多次。 */
    private var delivered = false

    private var dialog: AlertDialog? = null

    private val inspectRunnable = Runnable { inspectPage() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val match = ViewGroup.LayoutParams.MATCH_PARENT
        val root = FrameLayout(this)

        // 真实页面在底层跑 WAF 挑战 / 渲染验证码，用户看到的是遮罩 + 弹窗。
        webView = WebView(this)
        root.addView(webView, FrameLayout.LayoutParams(match, match))

        val overlay = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#CC000000"))
        }
        statusText = TextView(this).apply {
            text = "正在通过站点安全校验…"
            textSize = 15f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(60, 0, 60, 0)
        }
        overlay.addView(
            statusText,
            FrameLayout.LayoutParams(match, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER)
        )
        root.addView(overlay, FrameLayout.LayoutParams(match, match))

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
        captchaPolls = 0
        statusText.text =
            if (stage == 0) "正在通过站点安全校验…" else "正在领取签到奖励…"
        webView.loadUrl(if (stage == 0) APPLY_URL else DRAW_URL)
    }

    /** 取当前页面的 outerHTML，判断到哪一步了。 */
    private fun inspectPage() {
        if (delivered || waitingCaptcha) return
        mainHandler.removeCallbacks(inspectRunnable)
        webView.evaluateJavascript(HTML_JS) { raw ->
            if (delivered || waitingCaptcha) return@evaluateJavascript
            val html = decodeJsString(raw).orEmpty()
            if (html.isBlank() || isChallengePage(html)) {
                if (retries < MAX_RETRIES) {
                    retries++
                    // 挑战 cookie 已由页面 JS 写好，重新请求当前阶段 URL。
                    mainHandler.postDelayed({ if (!delivered) loadStage() }, 1200)
                } else {
                    fail("站点安全校验未通过，请稍后重试")
                }
                return@evaluateJavascript
            }
            retries = 0

            val notice = extractNotice(html)
            if (notice.isNotEmpty()) {
                if (stage == 0 && isCaptchaWrong(notice)) {
                    // 验证码认错：重新加载 apply 页换一张新图，再弹一次窗。
                    statusText.text = "验证码填写错误，请重新输入"
                    reloadApply()
                    return@evaluateJavascript
                }
                if (stage == 0 && notice.contains("恭喜")) {
                    // apply 已通过 → 去领奖励页拿最终提示。
                    stage = 1
                    statusText.text = "正在领取签到奖励…"
                    mainHandler.postDelayed({ if (!delivered) webView.loadUrl(DRAW_URL) }, 400)
                    return@evaluateJavascript
                }
                finishWithHtml(html)
                return@evaluateJavascript
            }

            if (stage == 0) {
                readCaptcha()
            } else {
                finishWithHtml(html)
            }
        }
    }

    /** 从 apply 页面里抠验证码图片（canvas → dataURL）。 */
    private fun readCaptcha() {
        webView.evaluateJavascript(CAPTCHA_JS) { raw ->
            if (delivered || waitingCaptcha) return@evaluateJavascript
            val data = decodeJsString(raw).orEmpty()
            when {
                data.startsWith("data:image") -> {
                    statusText.text = "请在弹窗中输入验证码"
                    showCaptchaDialog(data)
                }
                data == "NONE" -> {
                    // 页面没有验证码元素：多半是无需验证码的提示/跳转页，直接去领奖。
                    stage = 1
                    statusText.text = "正在领取签到奖励…"
                    mainHandler.postDelayed({ if (!delivered) webView.loadUrl(DRAW_URL) }, 400)
                }
                else -> {
                    // 验证码图片还在加载。
                    if (captchaPolls < MAX_CAPTCHA_POLLS) {
                        captchaPolls++
                        mainHandler.postDelayed(inspectRunnable, 800)
                    } else {
                        fail("签到页面的验证码未加载出来，请稍后重试")
                    }
                }
            }
        }
    }

    /** 弹窗：显示验证码图片 + 4 位数字输入框 + 确定/取消。 */
    private fun showCaptchaDialog(dataUrl: String) {
        if (delivered) return
        if (dialog?.isShowing == true) return
        waitingCaptcha = true

        val density = resources.displayMetrics.density
        val pad = (20 * density).toInt()
        val gap = (12 * density).toInt()

        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(pad, pad, pad, 0)
        }

        val caption = TextView(this).apply {
            text = "请输入下方 4 位验证码"
            textSize = 14f
            setTextColor(Color.parseColor("#475569"))
        }
        box.addView(caption)

        val image = ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                (150 * density).toInt(),
                (56 * density).toInt()
            ).apply { topMargin = gap }
            scaleType = ImageView.ScaleType.FIT_CENTER
            setBackgroundColor(Color.parseColor("#F1F5F9"))
        }
        applyDataUrl(image, dataUrl)
        box.addView(image)

        val input = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER
            filters = arrayOf(InputFilter.LengthFilter(4))
            hint = "4 位数字"
            gravity = Gravity.CENTER
            textSize = 20f
            maxLines = 1
            layoutParams = LinearLayout.LayoutParams(
                (150 * density).toInt(),
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = gap }
        }
        box.addView(input)

        dialog = AlertDialog.Builder(this)
            .setTitle("每日签到")
            .setView(box)
            .setPositiveButton("确定", null)
            .setNegativeButton("取消") { _, _ -> fail("已取消签到") }
            .setCancelable(false)
            .create()

        dialog?.setOnShowListener {
            dialog?.getButton(AlertDialog.BUTTON_POSITIVE)?.setOnClickListener {
                val code = input.text.toString().trim()
                if (code.length < 4) {
                    caption.text = "请把 4 位验证码填完整"
                    caption.setTextColor(Color.parseColor("#DC2626"))
                    return@setOnClickListener
                }
                dialog?.dismiss()
                waitingCaptcha = false
                statusText.text = "正在验证验证码…"
                submitCaptcha(code)
            }
        }
        dialog?.show()
    }

    private fun applyDataUrl(view: ImageView, dataUrl: String) {
        val comma = dataUrl.indexOf(',')
        if (comma < 0) return
        try {
            val bytes = Base64.decode(dataUrl.substring(comma + 1), Base64.DEFAULT)
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            if (bitmap != null) view.setImageBitmap(bitmap)
        } catch (_: Exception) {
            // 图片解码失败不致命：输入框仍可填，提交时会按错误码提示。
        }
    }

    /** 把用户填的 4 位验证码写回页面表单并提交。 */
    private fun submitCaptcha(code: String) {
        val js = "(function(){" +
            "var input=document.querySelector('input[name=\"seccodeverify\"]');" +
            "if(!input){return 'NOINPUT';}" +
            "input.value=" + JSONObject.quote(code) + ";" +
            "input.dispatchEvent(new Event('input',{bubbles:true}));" +
            "input.dispatchEvent(new Event('change',{bubbles:true}));" +
            "var form=input.form||(input.closest?input.closest('form'):null);" +
            "if(!form){return 'NOFORM';}" +
            "var btn=form.querySelector('button[type=\"submit\"],input[type=\"submit\"]');" +
            "if(!btn){btn=form.querySelector('button');}" +
            "if(btn){btn.click();}else{form.submit();}" +
            "return 'OK';" +
            "})()"
        webView.evaluateJavascript(js) { raw ->
            val result = decodeJsString(raw)
            if (result != "OK") {
                fail("签到页面结构异常（$result），请稍后重试")
                return@evaluateJavascript
            }
            // 页面跳转后 onPageFinished 会再巡检；这里兜底一次。
            mainHandler.postDelayed(inspectRunnable, 1500)
        }
    }

    /** 验证码错误后重新来一遍 apply 页（换新图）。 */
    private fun reloadApply() {
        dialog?.dismiss()
        dialog = null
        waitingCaptcha = false
        stage = 0
        retries = 0
        captchaPolls = 0
        mainHandler.postDelayed({ if (!delivered) loadStage() }, 600)
    }

    /** 从提示页 HTML 里抠 #messagetext 的文字。 */
    private fun extractNotice(html: String): String {
        val m = noticeRegex.find(html) ?: return ""
        return m.groupValues[1]
            .replace(tagRegex, " ")
            .replace("&nbsp;", " ")
            .replace("&amp;", "&")
            .replace(Regex("\\s+"), " ")
            .trim()
    }

    /** 验证码没通过（页面上通常是「抱歉，验证码填写错误」）。 */
    private fun isCaptchaWrong(notice: String): Boolean =
        notice.contains("验证码") &&
            (notice.contains("错") || notice.contains("失效") || notice.contains("过期"))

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
        dialog?.dismiss()
        setResult(RESULT_OK, Intent().putExtra(EXTRA_HTML, html))
        finish()
    }

    private fun fail(message: String) {
        if (delivered) return
        delivered = true
        mainHandler.removeCallbacksAndMessages(null)
        dialog?.dismiss()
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
        dialog?.dismiss()
        dialog = null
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
        private const val MAX_CAPTCHA_POLLS = 10

        private const val BASE_URL = "https://www.52pojie.cn/"
        private const val APPLY_URL = "https://www.52pojie.cn/home.php?mod=task&do=apply&id=2"
        private const val DRAW_URL = "https://www.52pojie.cn/home.php?mod=task&do=draw&id=2"

        /** 与 WebLoginActivity 保持一致的标准 Chrome 移动端 UA。 */
        private const val MOBILE_UA =
            "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

        private const val HTML_JS =
            "(function(){try{return document.documentElement?document.documentElement.outerHTML:'';}catch(e){return '';}})()"

        /** 返回 'NONE'（无验证码元素）、'WAIT'（图片未加载完）或 dataURL。 */
        private const val CAPTCHA_JS =
            "(function(){try{" +
                "var img=document.querySelector('img[src*=\"mod=seccode\"],img[id*=\"seccode\"]');" +
                "if(!img){return 'NONE';}" +
                "if(!img.complete||!img.naturalWidth){return 'WAIT';}" +
                "var c=document.createElement('canvas');" +
                "c.width=img.naturalWidth;c.height=img.naturalHeight;" +
                "c.getContext('2d').drawImage(img,0,0);" +
                "var d=c.toDataURL('image/png');" +
                "return d&&d.length>200?d:'WAIT';" +
                "}catch(e){return 'WAIT';}})()"

        private val noticeRegex = Regex(
            "(?is)<div[^>]*\\bid\\s*=\\s*[\"']messagetext[\"'][^>]*>(.*?)</div>"
        )
        private val tagRegex = Regex("(?is)<[^>]+>")
    }
}
