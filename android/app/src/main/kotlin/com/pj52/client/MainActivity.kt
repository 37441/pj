package com.pj52.client

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingLoginResult: MethodChannel.Result? = null
    private var pendingSignResult: MethodChannel.Result? = null
    private var pendingFetchResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openLoginPage" -> openLoginPage(result)
                "signViaWeb" -> signViaWeb(call.argument<List<String>>("cookies"), result)
                "fetchViaWeb" -> fetchViaWeb(
                    call.argument<String>("url"),
                    call.argument<List<String>>("cookies"),
                    result
                )
                else -> result.notImplemented()
            }
        }
    }

    /**
     * 拉起原生 WebView 登录窗口。
     *
     * 同一时间只允许一个登录请求；已有请求未完成时直接返回错误，
     * 避免两个 Result 互相覆盖导致前一个永远悬着。
     */
    private fun openLoginPage(result: MethodChannel.Result) {
        if (pendingLoginResult != null) {
            result.error("BUSY", "已有登录窗口在处理中", null)
            return
        }
        pendingLoginResult = result
        try {
            startActivityForResult(
                Intent(this, WebLoginActivity::class.java),
                REQUEST_WEB_LOGIN
            )
        } catch (error: Exception) {
            pendingLoginResult = null
            result.error("LAUNCH_FAILED", error.message, null)
        }
    }

    /**
     * 拉起 WebView 签到窗口（apply → draw），成功后把 draw 页 HTML 回传。
     *
     * 只在 Dio 被 WAF 挑战页拦下时调用；同一时间只允许一个请求。
     */
    private fun signViaWeb(cookies: List<String>?, result: MethodChannel.Result) {
        if (pendingSignResult != null) {
            result.error("BUSY", "已有签到窗口在处理中", null)
            return
        }
        pendingSignResult = result
        try {
            val intent = Intent(this, WebSignActivity::class.java)
            intent.putStringArrayListExtra(
                WebSignActivity.EXTRA_COOKIES,
                ArrayList(cookies ?: emptyList())
            )
            startActivityForResult(intent, REQUEST_WEB_SIGN)
        } catch (error: Exception) {
            pendingSignResult = null
            result.error("LAUNCH_FAILED", error.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_WEB_LOGIN) {
            finishLogin(resultCode, data)
            return
        }
        if (requestCode == REQUEST_WEB_SIGN) {
            finishSign(resultCode, data)
            return
        }
        if (requestCode == REQUEST_WEB_FETCH) {
            finishFetch(resultCode, data)
        }
    }

    /**
     * 拉起透明 WebView 抓页：给被 WAF 403 拦下的接口（账号资料）兜底。
     */
    private fun fetchViaWeb(url: String?, cookies: List<String>?, result: MethodChannel.Result) {
        if (url.isNullOrBlank()) {
            result.error("BAD_URL", "抓页地址为空", null)
            return
        }
        if (pendingFetchResult != null) {
            result.error("BUSY", "已有抓页请求在处理中", null)
            return
        }
        pendingFetchResult = result
        try {
            val intent = Intent(this, WebFetchActivity::class.java)
            intent.putExtra(WebFetchActivity.EXTRA_URL, url)
            intent.putStringArrayListExtra(
                WebFetchActivity.EXTRA_COOKIES,
                ArrayList(cookies ?: emptyList())
            )
            startActivityForResult(intent, REQUEST_WEB_FETCH)
        } catch (error: Exception) {
            pendingFetchResult = null
            result.error("LAUNCH_FAILED", error.message, null)
        }
    }

    private fun finishFetch(resultCode: Int, data: Intent?) {
        val result = pendingFetchResult ?: return
        pendingFetchResult = null

        if (resultCode == Activity.RESULT_OK) {
            val html = data?.getStringExtra(WebFetchActivity.EXTRA_HTML)
            if (html.isNullOrEmpty()) {
                result.error("EMPTY_HTML", "抓页窗口未返回页面", null)
            } else {
                result.success(html)
            }
            return
        }
        val error = data?.getStringExtra(WebFetchActivity.EXTRA_ERROR)
        if (error.isNullOrEmpty()) {
            result.success(null)
        } else {
            result.error("FETCH_FAILED", error, null)
        }
    }

    private fun finishLogin(resultCode: Int, data: Intent?) {
        val result = pendingLoginResult ?: return
        pendingLoginResult = null

        if (resultCode == Activity.RESULT_OK) {
            val cookies = data?.getStringExtra(WebLoginActivity.EXTRA_COOKIES)
            if (cookies.isNullOrEmpty()) {
                result.error("EMPTY_COOKIES", "登录窗口未返回 Cookie", null)
            } else {
                result.success(cookies)
            }
        } else {
            // 用户取消/返回：回 null，Dart 侧当成「未登录」处理。
            result.success(null)
        }
    }

    private fun finishSign(resultCode: Int, data: Intent?) {
        val result = pendingSignResult ?: return
        pendingSignResult = null

        if (resultCode == Activity.RESULT_OK) {
            val html = data?.getStringExtra(WebSignActivity.EXTRA_HTML)
            if (html.isNullOrEmpty()) {
                result.error("EMPTY_HTML", "签到窗口未返回页面", null)
            } else {
                result.success(html)
            }
            return
        }
        val error = data?.getStringExtra(WebSignActivity.EXTRA_ERROR)
        if (error.isNullOrEmpty()) {
            // 不是用户取消也没给原因：按失败返回给 Dart，由 Dart 统一提示。
            result.success(null)
        } else {
            result.error("SIGN_FAILED", error, null)
        }
    }

    companion object {
        private const val CHANNEL = "pj52/web_login"
        private const val REQUEST_WEB_LOGIN = 5201
        private const val REQUEST_WEB_SIGN = 5202
        private const val REQUEST_WEB_FETCH = 5203
    }
}
