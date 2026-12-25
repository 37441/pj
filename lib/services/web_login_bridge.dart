import 'dart:io';

import 'package:flutter/services.dart';

import '../core/logging/app_logger.dart';

/// WebView 签到结果：成功带 HTML，失败带原因（用户取消或站点未通过）。
class WebSignResult {
  const WebSignResult({this.html, this.error});

  final String? html;
  final String? error;

  bool get ok => html != null && html!.isNotEmpty;
}

/// 透明 WebView 抓页的结果。
class WebFetchResult {
  const WebFetchResult({this.html, this.error});

  final String? html;
  final String? error;

  bool get ok => html != null && html!.isNotEmpty;
}

/// 网页登录桥。
///
/// 为什么不用 Dart 侧的表单登录：站点把 Discuz 原生验证码换成了自建的
/// `cdc_recaptcha` 插件（按 Google reCAPTCHA → hCaptcha → Turnstile 探测），
/// 必须在真实浏览器环境完成一次人机验证才发 token。纯 HTTP 表单提交
/// 拿不到 token，只会永远回「验证码填写错误」。
///
/// 所以登录交给系统 WebView（[WebLoginActivity]），成功后它把整条 Cookie 头
/// 回传过来，这里再写进应用自己的持久化 cookie jar，之后所有 Dio 请求
/// 就自动带上登录态了。
abstract final class WebLoginBridge {
  static const MethodChannel _channel = MethodChannel('pj52/web_login');

  /// 打开网页登录。返回 `true` 表示拿到了 `_auth` cookie。
  ///
  /// 用户中途返回（取消登录）时返回 `false`，不抛异常。
  static Future<String?> openLoginPage() async {
    try {
      final result = await _channel.invokeMethod<String>('openLoginPage');
      if (result == null || result.isEmpty) return null;
      AppLog.i('auth', '网页登录返回 cookie 头');
      return result;
    } on PlatformException catch (error) {
      AppLog.w('auth', '网页登录失败', details: '${error.code} ${error.message}');
      return null;
    } on MissingPluginException {
      // 非 Android 平台（或调试时插件未注册）：明确记录，不静默吞掉。
      AppLog.w('auth', '当前平台不支持网页登录');
      return null;
    }
  }

  /// 在系统 WebView 里完成每日签到（弹窗验证码 → apply → draw），返回结果页 HTML。
  ///
  /// 站点 WAF 会拦纯 Dio 请求，验证码也必须由用户填；[WebSignActivity]
  /// 负责跑过挑战、弹窗收集 4 位验证码并提交表单。
  ///
  /// [cookies] 是应用 cookie jar 导出的 `name=value` 列表，原生侧注入 WebView，
  /// 保证 WebView 里带着当前登录态。
  static Future<WebSignResult> signViaWeb(List<String> cookies) async {
    try {
      final html = await _channel.invokeMethod<String>(
        'signViaWeb',
        <String, Object>{'cookies': cookies},
      );
      if (html == null || html.isEmpty) {
        return const WebSignResult(error: '签到窗口未返回页面');
      }
      AppLog.i('sign', 'WebView 签到返回页面 ${html.length} 字符');
      return WebSignResult(html: html);
    } on PlatformException catch (error) {
      AppLog.w('sign', 'WebView 签到失败', details: '${error.code} ${error.message}');
      return WebSignResult(error: error.message ?? '签到失败');
    } on MissingPluginException {
      AppLog.w('sign', '当前平台不支持 WebView 签到');
      return const WebSignResult(error: '当前平台不支持签到弹窗');
    }
  }

  /// 用系统 WebView 打开 [url] 并返回渲染后的 HTML。
  ///
  /// 给被 WAF 403 挑战页拦下的接口（如账号资料 `home.php?mod=space`）兜底：
  /// 挑战页靠 JS 跑出 WAF cookie，Dio 做不到。
  static Future<WebFetchResult> fetchViaWeb(String url, List<String> cookies) async {
    try {
      final html = await _channel.invokeMethod<String>(
        'fetchViaWeb',
        <String, Object>{'url': url, 'cookies': cookies},
      );
      if (html == null || html.isEmpty) {
        return const WebFetchResult(error: '抓页窗口未返回页面');
      }
      AppLog.i('web', 'WebView 抓页返回 ${html.length} 字符（$url）');
      return WebFetchResult(html: html);
    } on PlatformException catch (error) {
      AppLog.w('web', 'WebView 抓页失败', details: '${error.code} ${error.message}');
      return WebFetchResult(error: error.message ?? '抓页失败');
    } on MissingPluginException {
      AppLog.w('web', '当前平台不支持 WebView 抓页');
      return const WebFetchResult(error: '当前平台不支持网页抓取');
    }
  }

  /// 把原生 WebView 回传的 `name=value; name2=value2` 解析成 Cookie 列表。
  ///
  /// 只取 `52pojie.cn` 域下有意义的项；WebView 的 Cookie 头不带属性，
  /// 统一按 `domain=.52pojie.cn` + `path=/` 落库，与站点下发的行为一致。
  static List<Cookie> parseCookieHeader(String header) {
    final cookies = <Cookie>[];
    for (final raw in header.split(';')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final index = part.indexOf('=');
      if (index <= 0) continue;
      final name = part.substring(0, index).trim();
      final value = part.substring(index + 1).trim();
      if (name.isEmpty || value.isEmpty) continue;
      try {
        final cookie = Cookie(name, value)
          ..domain = '.52pojie.cn'
          ..path = '/';
        cookies.add(cookie);
      } catch (_) {
        // 名字或值里有非法字符时跳过，不让一条坏 cookie 毁掉整次登录。
        continue;
      }
    }
    return cookies;
  }
}
