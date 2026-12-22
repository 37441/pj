import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// HTML 解析的公共工具。
///
/// Discuz 的模板有几个固定套路，抽出来避免每个解析器重复踩坑：
/// * 数字被写成 `1万` / `287万`（`title` 属性里才是精确值）；
/// * 元素上的 `style="color: #F30012"` 需要提取；
/// * 文本里混着 `&nbsp;`、全角空格、连续空行。
abstract final class HtmlUtils {
  /// 解析 HTML 文本。
  static dom.Document parse(String html) => html_parser.parse(html);

  /// 元素的直接文本，去掉多余空白。
  static String text(dom.Element? element) {
    if (element == null) return '';
    return normalize(element.text);
  }

  /// 归一化空白：`&nbsp;` 已经由 html 包解成 U+00A0，这里统一成普通空格。
  static String normalize(String raw) {
    return raw
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u3000', ' ')
        .replaceAll(RegExp(r'[ \t\r\f\v]+'), ' ')
        .replaceAll(RegExp(r'\n\s*\n+'), '\n')
        .trim();
  }

  /// 去掉所有标签的纯文本（用于脚本片段、属性里混的 HTML）。
  static String stripTags(String html) => normalize(
        html
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'<[^>]+>'), ''),
      );

  /// 把 `1万` / `1234` 这样的计数转成整数。
  ///
  /// Discuz 的版块统计用中文单位显示，精确值放在 `title` 属性里，
  /// 所以调用方应优先传 `title`。
  static int? parseCount(String? raw) {
    if (raw == null) return null;
    final value = raw.replaceAll(RegExp(r'[,\s]'), '').trim();
    if (value.isEmpty) return null;
    final wan = RegExp(r'^([\d.]+)\s*万$').firstMatch(value);
    if (wan != null) {
      final base = double.tryParse(wan.group(1)!);
      return base == null ? null : (base * 10000).round();
    }
    final yi = RegExp(r'^([\d.]+)\s*亿$').firstMatch(value);
    if (yi != null) {
      final base = double.tryParse(yi.group(1)!);
      return base == null ? null : (base * 100000000).round();
    }
    return int.tryParse(RegExp(r'^-?\d+').firstMatch(value)?.group(0) ?? '');
  }

  /// 取元素 `style` 属性里的颜色，返回 `#RRGGBB` 或 `#RGB`。
  static String? styleColor(dom.Element? element) {
    final style = element?.attributes['style'];
    if (style == null) return null;
    final match = RegExp(r'color\s*:\s*([#\w]+)', caseSensitive: false).firstMatch(style);
    if (match == null) return null;
    final color = match.group(1)!.trim();
    if (color.startsWith('#') || RegExp(r'^[a-zA-Z]+$').hasMatch(color)) return color;
    return null;
  }

  /// 解析 `forum.php?mod=redirect&tid=123&goto=lastpost` 里的 tid。
  static int? tidFromRedirect(String? href) {
    if (href == null) return null;
    final match = RegExp(r'[?&]tid=(\d+)').firstMatch(href);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// 取 `<cite>` 里的作者与时间，Discuz 常见组合：
  /// `<cite><a>作者</a></cite><em>时间</em>`。
  static ({String? author, String? time}) citeAndTime(dom.Element? container) {
    if (container == null) return (author: null, time: null);
    final cite = container.querySelector('cite');
    final em = container.querySelector('em');
    final author = cite == null ? null : text(cite);
    final time = em == null ? null : text(em);
    return (
      author: (author == null || author.isEmpty) ? null : author,
      time: (time == null || time.isEmpty) ? null : time,
    );
  }
}
