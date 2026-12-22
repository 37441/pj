import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../utils/gbk_text.dart';
import 'api_exception.dart';

/// 一个响应体：原始字节 + 解码后的文本。
///
/// 保留字节是必要的：图片、附件下载走同一条通道，不能先当文本解码。
class ForumResponse {
  ForumResponse({
    required this.bytes,
    required this.text,
    required this.statusCode,
    this.headers = const {},
    this.finalUrl,
  });

  final Uint8List bytes;
  final String text;
  final int statusCode;
  final Map<String, String> headers;
  final String? finalUrl;

  String get contentType => headers['content-type'] ?? '';

  bool get isImage {
    final type = contentType.toLowerCase();
    return type.startsWith('image/');
  }
}

/// 论坛 HTTP 客户端。
///
/// 三件事必须在这里做对：
/// 1. **不自动解码**：Dio 默认按 UTF-8 解，Discuz 是 GBK，必须先拿字节再自己解；
/// 2. **Referer**：附件与头像校验 Referer，缺了就是 403；
/// 3. **拦截页识别**：WAF 挑战页 / Discuz 提示页 / 429 都要翻译成明确的错误类型，
///    否则上层会拿一段 JS 当 HTML 去解析，报一堆莫名其妙的解析失败。
class ForumHttpClient {
  ForumHttpClient({Dio? dio, this.userAgent = AppConfig.userAgent}) : _dio = dio ?? Dio();

  final Dio _dio;
  final String userAgent;

  static BaseOptions baseOptions({String userAgent = AppConfig.userAgent}) {
    return BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      sendTimeout: AppConfig.sendTimeout,
      followRedirects: true,
      maxRedirects: 5,
      responseType: ResponseType.bytes,
      headers: {
        'User-Agent': userAgent,
        'Accept-Language': AppConfig.acceptLanguage,
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
        'Accept-Encoding': 'gzip, deflate',
        'Connection': 'keep-alive',
      },
      validateStatus: (_) => true,
    );
  }

  /// GET 一个页面并解码。
  Future<ForumResponse> get(
    String path, {
    Map<String, dynamic>? query,
    String? referer,
    bool isAttachment = false,
  }) {
    return _request(
      () => _dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(headers: _headers(referer: referer, isAttachment: isAttachment)),
      ),
      label: isAttachment ? 'IMG' : 'GET',
    );
  }

  /// POST 表单（Discuz 全部是 `application/x-www-form-urlencoded`）。
  ///
  /// 表单值按 **GBK** 编码后拼串：Discuz 期望的是站点编码，
  /// 用 UTF-8 提交中文（搜索词、帖子正文）会变成乱码。
  Future<ForumResponse> postForm(
    String path, {
    required Map<String, String> fields,
    String? referer,
    bool noFollowRedirect = false,
    bool allowNoticePage = false,
  }) {
    final body = fields.entries
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${GbkText.encodeQueryComponent(e.value)}')
        .join('&');
    return _request(
      () => _dio.post<List<int>>(
        path,
        data: body,
        options: Options(
          // 登录成功是 302；跟随重定向会拿到 200 的落地页，
          // 上层就永远看不到 location，也没法判成功。
          followRedirects: !noFollowRedirect,
          headers: <String, dynamic>{
            ..._headers(referer: referer),
            'Content-Type': 'application/x-www-form-urlencoded',
          },
        ),
      ),
      label: 'POST',
      allowNoticePage: allowNoticePage,
    );
  }

  Map<String, dynamic> _headers({String? referer, bool isAttachment = false}) {
    return {
      if (referer != null) 'Referer': referer,
      if (isAttachment) 'Referer': AppConfig.imageReferer,
    };
  }

  Future<ForumResponse> _request(
    Future<Response<List<int>>> Function() send, {
    String? label,
    bool allowNoticePage = false,
  }) async {
    final stopwatch = Stopwatch()..start();
    Response<List<int>> response;
    try {
      response = await send();
    } on DioException catch (error) {
      stopwatch.stop();
      final url = error.requestOptions.uri.toString();
      final message = _describeDioError(error);
      // 网络层失败最容易误判成「站点挂了」，把真实 URL 与耗时记下来才能定位。
      AppLog.e(
        'http',
        '${label ?? 'GET'} 失败（$message）',
        error: error.type.name,
        details: '$url · ${stopwatch.elapsedMilliseconds}ms',
        stack: error.stackTrace,
      );
      throw ApiException(
        message,
        kind: ApiErrorKind.network,
        statusCode: error.response?.statusCode,
      );
    }

    final raw = response.data;
    final bytes = raw == null ? Uint8List(0) : Uint8List.fromList(raw);
    final headers = <String, String>{};
    response.headers.forEach((key, values) {
      if (values.isNotEmpty) headers[key.toLowerCase()] = values.join(', ');
    });

    final status = response.statusCode ?? 0;
    final contentType = headers['content-type'] ?? '';
    stopwatch.stop();

    // 每个请求都留一行：排查时能看出「到底请求了哪个地址、几毫秒、多大」。
    AppLog.d(
      'http',
      '${label ?? 'GET'} $status ${bytes.length}B',
      details: '${response.realUri} · ${stopwatch.elapsedMilliseconds}ms',
    );

    // 图片/二进制：不解码文本，直接交给上层。
    if (contentType.toLowerCase().startsWith('image/')) {
      if (status >= 400) {
        AppLog.w('http', '图片下载失败 $status', details: response.realUri.toString());
        throw ApiException('图片下载失败', kind: ApiErrorKind.network, statusCode: status);
      }
      return ForumResponse(
        bytes: bytes,
        text: '',
        statusCode: status,
        headers: headers,
        finalUrl: response.realUri.toString(),
      );
    }

    final String text;
    try {
      text = GbkText.decode(bytes, contentType: contentType);
    } catch (error, stack) {
      // 解码失败时把 content-type 与字节数记下来：
      // 多半是拿到的不是 HTML（比如 WAF 的 js 或空响应）。
      AppLog.e(
        'decode',
        'GBK 解码失败',
        error: error,
        stack: stack,
        details: '${response.realUri} · $contentType · ${bytes.length}B',
      );
      rethrow;
    }
    final result = ForumResponse(
      bytes: bytes,
      text: text,
      statusCode: status,
      headers: headers,
      finalUrl: response.realUri.toString(),
    );

    _ensureUsable(result, allowNoticePage: allowNoticePage);
    return result;
  }

  /// 把「不是正常页面」的响应翻译成异常。
  ///
  /// 每个分支都记日志：这类问题在用户侧只表现为「打不开」，
  /// 但 WAF 拦截、提示页、真 5xx 的处理方式完全不同，必须区分。
  /// [allowNoticePage] 为 true 时，站点提示页（如登录失败）不抛异常，
  /// 而是交给上层解析 —— 登录失败的原因就在提示页里。
  void _ensureUsable(ForumResponse response, {bool allowNoticePage = false}) {
    final status = response.statusCode;
    final text = response.text;
    final url = response.finalUrl ?? '';

    if (status == 429) {
      AppLog.w('http', '429 请求过于频繁', details: url);
      throw const ApiException('请求过于频繁（429）', kind: ApiErrorKind.wafBlocked, statusCode: 429);
    }
    if (status == 403 || status == 412) {
      AppLog.w('http', '$status 访问被拒绝', details: url);
      throw ApiException('访问被拒绝（$status）', kind: ApiErrorKind.wafBlocked, statusCode: status);
    }
    if (status >= 500) {
      AppLog.e('http', '服务端 $status', details: '$url · ${AppLogger.snippet(text)}');
      throw ApiException('服务端错误', kind: ApiErrorKind.server, statusCode: status);
    }
    if (status == 0) {
      AppLog.e('http', '无响应', details: url);
      throw const ApiException('无响应', kind: ApiErrorKind.network);
    }

    if (_looksLikeWafChallenge(text)) {
      AppLog.w('http', 'WAF 挑战页', details: '$url · ${AppLogger.snippet(text, max: 200)}');
      throw const ApiException('WAF 挑战页', kind: ApiErrorKind.wafBlocked, statusCode: 403);
    }

    // Discuz 的「如果您的浏览器没有自动跳转」页：200 返回，正文只有一句跳转提示。
    // 这**不是**错误 —— 帖子被移动/合并、需要登录后才能看时会出现。
    // 之前把它当提示页抛异常，于是整页打不开。
    final redirect = extractDiscuzRedirect(text);
    if (redirect != null) {
      AppLog.w('http', '站点跳转页', details: '$url → ${redirect.target ?? '未知'}');
      throw ApiException(
        redirect.message ?? '页面需要跳转，请稍后重试',
        kind: redirect.needsLogin ? ApiErrorKind.unauthorized : ApiErrorKind.forumMessage,
        statusCode: status,
        forumMessage: redirect.message,
      );
    }

    final notice = _extractDiscuzNotice(text);
    if (notice != null) {
      final isAuth = _noticeIsAuth(notice);
      if (allowNoticePage) {
        AppLog.i('http', '站点提示页（交由上层处理）', details: '$url · $notice');
        return;
      }
      AppLog.w('http', '站点提示页${isAuth ? '（需登录）' : ''}', details: '$url · $notice');
      throw ApiException(
        notice,
        kind: isAuth ? ApiErrorKind.unauthorized : ApiErrorKind.forumMessage,
        statusCode: status,
        forumMessage: notice,
      );
    }
  }

  /// 玄武盾的 JS 挑战页特征：只有脚本、没有正文、含 `wzws` / 密集的
  /// `function(` 混淆。
  static bool _looksLikeWafChallenge(String html) {
    if (html.isEmpty) return false;
    final lower = html.toLowerCase();
    if (lower.contains('wzws-waf') || lower.contains('wzws-ray')) return true;
    final hasBody = lower.contains('<div id="postlist"') ||
        lower.contains('<div id="threadlist') ||
        lower.contains('class="fl_tb"') ||
        lower.contains('id="ct"');
    if (hasBody) return false;
    final scriptHeavy = RegExp(r'<script').allMatches(lower).length;
    return scriptHeavy > 0 && lower.contains('please enable javascript');
  }

  /// Discuz 的提示页：`<div class="alert_error">…</div>` 或
  /// `<div id="messagetext">`。取正文当错误消息。
  static String? _extractDiscuzNotice(String html) {
    if (!html.contains('提示信息') && !html.contains('alert_error') && !html.contains('alert_info')) {
      return null;
    }
    final alert = RegExp(r'<div class="alert_(?:error|info|right)">(.*?)</div>', dotAll: true)
        .firstMatch(html);
    if (alert != null) {
      final plain = _stripTags(alert.group(1)!);
      if (plain.isNotEmpty) return plain;
    }
    final message = RegExp(r'<div id="messagetext"[^>]*>(.*?)</div>', dotAll: true).firstMatch(html);
    if (message != null) {
      final plain = _stripTags(message.group(1)!);
      if (plain.isNotEmpty) return plain;
    }
    final title = RegExp(r'<title>([^<]*)</title>').firstMatch(html);
    if (title != null && title.group(1)!.contains('提示信息')) {
      return '站点返回提示信息页';
    }
    return null;
  }

  static String _stripTags(String html) => stripTags(html);

  static bool _noticeIsAuth(String message) {
    const hints = ['请先登录', '需要登录', '登录后才能', '您需要登录', '登录后才可以', '尚未登录'];
    return hints.any(message.contains);
  }
  static String _describeDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return '连接超时';
      case DioExceptionType.sendTimeout:
        return '发送超时';
      case DioExceptionType.receiveTimeout:
        return '接收超时';
      case DioExceptionType.badCertificate:
        return '证书校验失败';
      case DioExceptionType.connectionError:
        return '连接失败';
      case DioExceptionType.cancel:
        return '请求已取消';
      case DioExceptionType.badResponse:
        return '响应异常';
      case DioExceptionType.unknown:
        return error.message ?? '未知错误';
      default:
        return '请求失败';
    }
  }
}

/// 便于单测与调试：把 GBK 字节解码成文本。
String decodeGbkBytes(List<int> bytes) => gbk.decode(bytes, allowMalformed: true);

/// 便于单测：把文本按 GBK 编码。
Uint8List encodeGbkText(String text) => Uint8List.fromList(gbk.encode(text));

/// 便于单测：UTF-8 字节。
Uint8List encodeUtf8Text(String text) => Uint8List.fromList(utf8.encode(text));

/// Discuz 跳转页信息（`<div id="messagelink">`）。
class DiscuzRedirect {
  const DiscuzRedirect({this.message, this.target, this.needsLogin = false});

  final String? message;
  final String? target;
  final bool needsLogin;
}

/// Discuz 跳转页：`<div id="messagelink">` 里带「自动跳转」与目标链接。
///
/// 判定条件必须只看 `messagelink`，**不能**看「自动跳转」字样。
/// 原因是每个正常页面都内嵌了一段 AJAX 占位模板：
///
/// ```html
/// <div class="nfl" id="main_succeed" style="display: none">
///   <a id="succeedmessage_href">如果您的浏览器没有自动跳转，请点击此链接</a>
/// ```
///
/// 登录页、帖子页都有这段，且 `display:none`。之前用「含自动跳转」
/// 作为条件，于是所有正常页面都被误判成跳转页 —— 登录一点就报
/// 「页面需要跳转」，帖子也打不开。
DiscuzRedirect? extractDiscuzRedirect(String html) {
  // 真正的跳转页一定有 messagelink 容器；占位模板没有。
  if (!html.contains('messagelink')) return null;

  // 正文：优先取 messagelink 内部，取不到再看页面标题。
  String? message;
  final box = RegExp(
    r'<div[^>]+id="messagelink"[^>]*>(.*?)</div>',
    dotAll: true,
  ).firstMatch(html);
  if (box != null) {
    final plain = stripTags(box.group(1)!);
    if (plain.isNotEmpty) message = plain;
  }
  message ??= stripTags(
    RegExp(r'<title>([^<]*)</title>').firstMatch(html)?.group(1) ?? '',
  );
  if (message.isEmpty) message = '页面需要跳转';

  // 目标地址：messagelink 里的第一个链接。
  String? target;
  if (box != null) {
    final link = RegExp(r'href="([^"]+)"').firstMatch(box.group(1)!);
    if (link != null) target = link.group(1);
  }
  target ??= RegExp(r'href="([^"]*mod=logging[^"]*)"').firstMatch(html)?.group(1);

  final needsLogin = message.contains('登录') ||
      (target != null &&
          (target.contains('mod=logging') || target.contains('action=login')));

  return DiscuzRedirect(message: message, target: target, needsLogin: needsLogin);
}

/// 去标签取纯文本（Discuz 提示页/跳转页共用）。
String stripTags(String html) {
  return html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
}
