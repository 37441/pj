import 'dart:io';

import 'package:flutter/services.dart';

import '../core/logging/app_logger.dart';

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

  /// 在系统 WebView 里完成每日签到（task apply → task draw），返回 draw 页 HTML。
  ///
  /// 只在 Dio 被 WAF 挑战页 403 拦下时调用：挑战页要靠 JS 跑出 WAF cookie，
  /// Dio 做不到，WebView 可以。
  ///
  /// [cookies] 是应用 cookie jar 导出的 `name=value` 列表，原生侧注入 WebView，
  /// 保证 WebView 里带着当前登录态。
  /// 用户取消或窗口异常时返回 null（不抛异常）。
  static Future<String?> signViaWeb(List<String> cookies) async {
    try {
      final html = await _channel.invokeMethod<String>(
        'signViaWeb',
        <String, Object>{'cookies': cookies},
      );
      if (html == null || html.isEmpty) return null;
      AppLog.i('sign', 'WebView 签到返回页面 ${html.length} 字符');
      return html;
    } on PlatformException catch (error) {
      AppLog.w('sign', 'WebView 签到失败', details: '${error.code} ${error.message}');
      return null;
    } on MissingPluginException {
      AppLog.w('sign', '当前平台不支持 WebView 签到');
      return null;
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
