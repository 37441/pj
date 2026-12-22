import '../config/app_config.dart';

/// URL 归一化。
///
/// Discuz 页面里的链接写法极其不统一：`thread-1-1-1.html`、
/// `./thread-1-1-1.html`、`/thread-1-1-1.html`、`//cdn.x/y.png`、
/// 裸域名 `attach.52pojie.cn/...`、甚至 `javascript:;`。解析器统一走这里。
abstract final class UrlUtils {
  /// 把任意 href/src 变成绝对 URL；无法解析时返回 null。
  static String? absolute(String? raw, {String? base}) {
    if (raw == null) return null;
    final value = raw.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('javascript:') ||
        value.startsWith('data:') ||
        value.startsWith('mailto:') ||
        value.startsWith('#')) {
      return null;
    }
    if (value.startsWith('//')) return 'https:$value';

    final root = base ?? AppConfig.baseUrl;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    // 裸域名：`attach.52pojie.cn/forum/...`
    if (_looksLikeBareHost(value)) return 'https://$value';

    if (value.startsWith('/')) return '$root$value';
    return '$root/$value';
  }

  static bool _looksLikeBareHost(String value) {
    final slash = value.indexOf('/');
    final head = slash < 0 ? value : value.substring(0, slash);
    if (!head.contains('.')) return false;
    // 排除 `thread-1-1-1.html` 这类以 .html 结尾的相对文件名。
    const suffixes = ['.html', '.php', '.png', '.jpg', '.jpeg', '.gif', '.webp', '.zip', '.rar'];
    for (final suffix in suffixes) {
      if (value.toLowerCase().endsWith(suffix) && slash < 0) return false;
    }
    return RegExp(r'^[\w\-]+(\.[\w\-]+)+$').hasMatch(head);
  }

  /// 从 `thread-12345-1-1.html` 或 `forum.php?mod=viewthread&tid=12345`
  /// 里取出 tid。取不到返回 null。
  static int? extractTid(String? url) {
    if (url == null) return null;
    final pretty = RegExp(r'thread-(\d+)-\d+-\d+\.html').firstMatch(url);
    if (pretty != null) return int.tryParse(pretty.group(1)!);
    final plain = RegExp(r'thread-(\d+)\.html').firstMatch(url);
    if (plain != null) return int.tryParse(plain.group(1)!);
    final query = RegExp(r'[?&]tid=(\d+)').firstMatch(url);
    if (query != null) return int.tryParse(query.group(1)!);
    return null;
  }

  /// 从 `forum-2-1.html` 或 `fid=2` 里取出 fid。
  static int? extractFid(String? url) {
    if (url == null) return null;
    final pretty = RegExp(r'forum-(\d+)-\d+\.html').firstMatch(url);
    if (pretty != null) return int.tryParse(pretty.group(1)!);
    final query = RegExp(r'[?&]fid=(\d+)').firstMatch(url);
    if (query != null) return int.tryParse(query.group(1)!);
    return null;
  }

  /// 从 `home.php?mod=space&uid=123` 或 `?uid=123` 里取出 uid。
  static int? extractUid(String? url) {
    if (url == null) return null;
    final m = RegExp(r'[?&]uid=(\d+)').firstMatch(url);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  /// 主题详情页 URL（第 [page] 页）。
  static String threadUrl(int tid, {int page = 1}) =>
      page <= 1 ? '${AppConfig.baseUrl}/thread-$tid-1-1.html' : '${AppConfig.baseUrl}/thread-$tid-$page-1.html';

  /// 版块列表页 URL（第 [page] 页）。
  static String forumUrl(int fid, {int page = 1}) =>
      '${AppConfig.baseUrl}/forum-$fid-$page.html';

  /// 用户主页 URL。
  static String spaceUrl(int uid) =>
      '${AppConfig.baseUrl}/home.php?mod=space&uid=$uid';

  /// 站内相对链接转成可在浏览器打开的绝对链接。
  static String forExternal(String url) => absolute(url) ?? url;

  /// 是否为站内链接（用于决定用内置页还是外部浏览器打开）。
  static bool isSiteUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return uri.host.endsWith('52pojie.cn');
  }
}
