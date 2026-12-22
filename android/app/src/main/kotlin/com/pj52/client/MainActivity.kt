package com.pj52.client

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingLoginResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openLoginPage" -> openLoginPage(result)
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

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_WEB_LOGIN) return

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

    companion object {
        private const val CHANNEL = "pj52/web_login"
        private const val REQUEST_WEB_LOGIN = 5201
    }
}
