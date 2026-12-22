import 'package:url_launcher/url_launcher.dart';

/// 用系统浏览器/应用打开链接。
///
/// 返回 `false` 表示系统没有能处理该链接的应用（或用户拒绝）。
Future<bool> openWithSystem(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  try {
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    // 部分 ROM 上 canLaunchUrl 会误报 false，直接试一次。
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
