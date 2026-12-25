import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'cookie_header.dart';

/// Cookie 管理。
///
/// Discuz 的登录态完全靠 cookie（`htVC_2132_auth` / `htVC_2132_saltkey`），
/// 必须持久化到磁盘，否则每次冷启动都要重新登录。
///
/// 注意：cookie 文件里有 auth token，属于凭据，不要打印到日志。
class CookieManager {
  CookieManager._(this._jar);

  final PersistCookieJar _jar;

  /// 全局实例。图片加载器拿不到 AppState，只能走这里。
  ///
  /// 在 [create] 完成后赋值，之前为 null（图片加载会自动降级为匿名请求）。
  static CookieManager? shared;

  /// 初始化持久化 jar。目录取应用支持目录，随应用卸载清除。
  static Future<CookieManager> create() async {
    final dir = await getApplicationSupportDirectory();
    final cookieDir = Directory('${dir.path}/cookies');
    if (!cookieDir.existsSync()) {
      cookieDir.createSync(recursive: true);
    }
    final jar = PersistCookieJar(
      ignoreExpires: false,
      storage: FileStorage(cookieDir.path),
    );
    await jar.forceInit();
    final manager = CookieManager._(jar);
    shared = manager;
    return manager;
  }

  /// 把 cookie 拦截器装到 Dio 上。
  void attach(Dio dio) {
    dio.interceptors.add(ForumCookieInterceptor(_jar));
  }

  /// 当前是否有登录 cookie（不校验有效性，只看有没有）。
  Future<bool> hasAuthCookie() async {
    final cookies = await _jar.loadForRequest(Uri.parse('https://www.52pojie.cn/'));
    return cookies.any((c) => c.name.endsWith('_auth') && c.value.isNotEmpty);
  }

  /// 列出当前 jar 里会发给 [uri] 的 cookie 名（按去重后的请求头口径）。
  Future<List<String>> namesFor(Uri uri) async {
    final cookies = await _jar.loadForRequest(uri);
    final seen = <String>{};
    final names = <String>[];
    for (final c in cookies) {
      if (seen.add(c.name)) names.add(c.name);
    }
    return names;
  }

  /// 导出会发给主站的 cookie，`name=value` 形式，供原生 WebView 注入登录态。
  ///
  /// 同名 cookie 只取 jar 给出的第一个（loadForRequest 已经按域名/路径排好序），
  /// 和 [headerFor] 的口径一致。
  Future<List<String>> exportForWeb() async {
    final cookies = await _jar.loadForRequest(Uri.parse('https://www.52pojie.cn/'));
    final seen = <String>{};
    final list = <String>[];
    for (final c in cookies) {
      if (c.value.isEmpty || !seen.add(c.name)) continue;
      list.add('${c.name}=${c.value}');
    }
    return list;
  }

  /// 退出登录：清空全部 cookie。
  Future<void> clear() async {
    await _jar.deleteAll();
  }

  /// 写入一串 `name=value; name2=value2` 形式的 Cookie 头。
  ///
  /// 用于网页登录成功后把 WebView 的 cookie 搬进应用自己的 jar：
  /// 原生侧只能拿到「Cookie 请求头」这一个形态（属性已丢），
  /// 所以统一按站点主域 `.52pojie.cn` + `/` 落库。
  ///
  /// **整份替换**：先清空旧 cookie 再写。之前每次登录成功都往 jar 里
  /// 追加一份新的，于是同一个名字在 `www.52pojie.cn`（host 桶）和
  /// `.52pojie.cn`（domain 桶）各留一份；请求时 host 桶先出、domain 桶
  /// 后出，`Cookie` 头里出现两个 `htVC_2132_saltkey`，PHP 取第一个（旧的），
  /// auth 解不开，于是「已拿到凭据但站点未确认登录」。
  Future<void> saveHeader(
    String header, {
    String uri = 'https://www.52pojie.cn/',
  }) async {
    final folded = foldCookieHeader(header);
    if (folded.isEmpty) return;
    final cookies = <Cookie>[];
    folded.forEach((name, value) {
      try {
        cookies.add(
          Cookie(name, value)
            ..domain = '.52pojie.cn'
            ..path = '/',
        );
      } catch (_) {
        // 跳过非法项：一条坏 cookie 不该让整次登录失败。
      }
    });
    if (cookies.isEmpty) return;
    await _jar.deleteAll();
    await _jar.saveFromResponse(Uri.parse(uri), cookies);
  }

  /// 给图片请求用的 Referer 头，附带当前 cookie（附件需要登录态才可下载）。
  Future<Map<String, String>> headersFor(String url) async {
    final cookies = await _jar.loadForRequest(Uri.parse(url));
    if (cookies.isEmpty) return const {};
    return {
      'Cookie': buildCookieHeader(cookies),
    };
  }

  /// 直接给出该 URI 对应的 `Cookie` 头字符串（空字符串表示没有）。
  ///
  /// 验证码图必须带会话 cookie：站点把验证码绑在会话上，
  /// 换一个会话拿到的图与校验用的不是同一张。
  Future<String> headerFor(Uri uri) async {
    final cookies = await _jar.loadForRequest(uri);
    if (cookies.isEmpty) return '';
    return buildCookieHeader(cookies);
  }
}

/// Cookie 读写拦截器。
///
/// 自己实现而不用 `dio_cookie_manager`：那个包只支持内存 jar，
/// 我们要的是落盘持久化（[PersistCookieJar]）。
class ForumCookieInterceptor extends Interceptor {
  ForumCookieInterceptor(this._jar);

  final PersistCookieJar _jar;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _jar.loadForRequest(options.uri).then((cookies) {
      if (cookies.isNotEmpty) {
        options.headers['Cookie'] = buildCookieHeader(cookies);
      }
      handler.next(options);
    }).catchError((Object error, StackTrace stack) {
      // cookie 读取失败不应阻断请求，匿名访问绝大多数页面也能用。
      handler.next(options);
    });
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final raw = response.headers['set-cookie'];
    if (raw == null || raw.isEmpty) {
      handler.next(response);
      return;
    }
    final cookies = raw.map((value) => _parseSetCookie(value, response.requestOptions.uri)).toList();
    _jar
        .saveFromResponse(response.requestOptions.uri, cookies)
        .then((_) => handler.next(response))
        .catchError((Object error, StackTrace stack) => handler.next(response));
  }

  static Cookie _parseSetCookie(String raw, Uri uri) {
    final parts = raw.split(';');
    final pair = parts.first;
    final eq = pair.indexOf('=');
    final name = eq < 0 ? pair.trim() : pair.substring(0, eq).trim();
    final value = eq < 0 ? '' : pair.substring(eq + 1).trim();
    final cookie = Cookie(name, value);

    for (final attribute in parts.skip(1)) {
      final trimmed = attribute.trim();
      final index = trimmed.indexOf('=');
      final key = (index < 0 ? trimmed : trimmed.substring(0, index)).toLowerCase();
      final attrValue = index < 0 ? '' : trimmed.substring(index + 1).trim();
      switch (key) {
        case 'path':
          cookie.path = attrValue.isEmpty ? '/' : attrValue;
        case 'domain':
          cookie.domain = attrValue;
        case 'expires':
          final parsed = _parseCookieDate(attrValue);
          if (parsed != null) cookie.expires = parsed;
        case 'max-age':
          final seconds = int.tryParse(attrValue);
          if (seconds != null) {
            cookie.expires = DateTime.now().add(Duration(seconds: seconds));
          }
        case 'secure':
          cookie.secure = true;
        case 'httponly':
          cookie.httpOnly = true;
      }
    }
    if ((cookie.path ?? '').isEmpty) cookie.path = '/';
    // 站点 cookie 没写 domain 时按当前主机处理，避免 cookie 被丢弃。
    if ((cookie.domain ?? '').isEmpty) cookie.domain = uri.host;
    return cookie;
  }

  /// RFC 6265 的 cookie 日期：`Wed, 20-Jan-2027 05:50:02 GMT`。
  static DateTime? _parseCookieDate(String value) {
    final match = RegExp(
      r'(\d{1,2})[-\s]([A-Za-z]{3})[-\s](\d{2,4})\s+(\d{2}):(\d{2}):(\d{2})',
    ).firstMatch(value);
    if (match == null) return null;
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final month = months[match.group(2)!.toLowerCase()];
    if (month == null) return null;
    var year = int.tryParse(match.group(3)!) ?? 0;
    if (year < 100) year += 2000;
    try {
      return DateTime.utc(
        year,
        month,
        int.parse(match.group(1)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
        int.parse(match.group(6)!),
      );
    } on ArgumentError {
      return null;
    }
  }
}
