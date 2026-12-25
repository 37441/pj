/// 全站常量。52pojie.cn 是 Discuz! X 论坛，页面编码为 **GBK**。
///
/// 这里的 UA 同时被 Dio 与图片加载器使用：附件服务器
/// (`attach.52pojie.cn`) 校验 Referer，UA/Referer 不一致会 403。
abstract final class AppConfig {
  static const String baseUrl = 'https://www.52pojie.cn';
  static const String staticHost = 'https://static.52pojie.cn';
  static const String attachHost = 'https://attach.52pojie.cn';
  static const String avatarHost = 'https://avatar.52pojie.cn';

  /// 应用版本号；发版时同步抬 pubspec.yaml 的 version。
  static const String appVersion = '1.1.0';

  static const String siteName = '吾爱破解';
  static const String siteHost = 'www.52pojie.cn';

  /// 桌面 UA：论坛的桌面模板才会输出查看数、评分、附件等完整信息。
  static const String userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static const String acceptLanguage = 'zh-CN,zh;q=0.9';

  /// 附件图片防盗链要求的 Referer。
  static const String imageReferer = '$baseUrl/';

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 25);
  static const Duration sendTimeout = Duration(seconds: 20);

  /// 每页主题数（Discuz 默认 20，实际以页面为准）。
  static const int threadsPerPage = 20;

  /// 搜索词过长时截断，避免 URL 超长被 WAF 拒绝。
  static const int maxSearchLength = 40;

  static const String noAvatar = '$avatarHost/images/noavatar_middle.gif';
}
