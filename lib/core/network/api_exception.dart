/// 统一的接口错误分类。UI 根据 [kind] 决定展示什么（重试 / 去登录 / 弹提示）。
enum ApiErrorKind {
  /// 网络不可达 / 超时。
  network,

  /// 论坛侧的提示页（"提示信息" 页面，例如"需要登录"、"帖子不存在"）。
  forumMessage,

  /// 被 WAF（玄武盾）拦截：返回 JS 挑战页、429、403。
  wafBlocked,

  /// 未登录或登录失效。
  unauthorized,

  /// 服务端 5xx。
  server,

  /// 返回内容无法识别（解析失败）。
  parse,
}

class ApiException implements Exception {
  const ApiException(this.message, {this.kind = ApiErrorKind.network, this.statusCode, this.forumMessage});

  final String message;
  final ApiErrorKind kind;
  final int? statusCode;

  /// 论坛提示页里的正文（已去 HTML）。
  final String? forumMessage;

  bool get isUnauthorized => kind == ApiErrorKind.unauthorized;

  bool get isWaf => kind == ApiErrorKind.wafBlocked;

  /// 是否适合直接给用户看。
  String get userMessage => switch (kind) {
        ApiErrorKind.network => '网络连接失败：$message',
        ApiErrorKind.forumMessage => forumMessage ?? message,
        ApiErrorKind.wafBlocked => '访问被站点安全校验拦截，请稍后重试或切换网络',
        ApiErrorKind.unauthorized => '需要登录后才能查看',
        ApiErrorKind.server => '服务器开小差了（$statusCode），请稍后再试',
        ApiErrorKind.parse => '页面结构无法识别：$message',
      };

  @override
  String toString() => 'ApiException($kind, $statusCode): $message';
}
