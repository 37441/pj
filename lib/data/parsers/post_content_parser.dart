import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 帖子正文解析器。
///
/// Discuz 的正文是**富文本 HTML 混排**：`<font color>`、`<strong>`、`<pre>`
/// 代码块、`<div class="quote">` 引用、`<img zoomfile>` 附件图、`<ignore_js_op>`
/// 附件提示块全部揉在一个 `td.t_f` 里。这里把它走成一棵**扁平节点列表**，
/// 渲染层只需按节点类型画，不再碰 HTML。
///
/// 设计取舍：
/// * 样式状态（粗体/颜色/字号）用不可变 `_Style` 向下传，避免嵌套时互相污染；
/// * 遇到块级元素先 flush 文本缓冲，保证段落顺序不错乱；
/// * 认不出的标签继续下钻而不是丢弃，宁可少一层结构也不要丢内容。
abstract final class PostContentParser {
  static List<PostNode> parse(dom.Element? container) {
    if (container == null) return const [];
    final builder = _Builder();
    builder.walkChildren(container, const _Style());
    builder.flush();
    return builder.take();
  }

  /// 直接对 HTML 片段解析，便于单测。
  static List<PostNode> parseHtml(String html) =>
      parse(HtmlUtils.parse(html).body);
}

/// 不可变的内联样式状态。
class _Style {
  const _Style({this.bold = false, this.italic = false, this.color, this.size});

  final bool bold;
  final bool italic;
  final String? color;
  final int? size;

  _Style merge({bool? bold, bool? italic, String? color, int? size}) => _Style(
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        color: color ?? this.color,
        size: size ?? this.size,
      );

  bool get isPlain => !bold && !italic && color == null && size == null;
}

class _Builder {
  final List<PostNode> _nodes = [];
  final StringBuffer _buffer = StringBuffer();
  _Style _bufferStyle = const _Style();

  List<PostNode> take() => List.unmodifiable(_nodes);

  /// 把文本缓冲落成一个 TextNode。
  void flush() {
    final text = _buffer.toString();
    _buffer.clear();
    if (text.trim().isEmpty) return;
    _nodes.add(TextNode(
      text,
      bold: _bufferStyle.bold,
      italic: _bufferStyle.italic,
      color: _bufferStyle.color,
      size: _bufferStyle.size,
    ));
  }

  void _write(String text, _Style style) {
    if (text.isEmpty) return;
    // 样式变化时先落盘，保证同段文本不会串样式。
    if (_buffer.isNotEmpty && !_sameStyle(style, _bufferStyle)) flush();
    _bufferStyle = style;
    _buffer.write(text);
  }

  static bool _sameStyle(_Style a, _Style b) =>
      a.bold == b.bold && a.italic == b.italic && a.color == b.color && a.size == b.size;

  void walkChildren(dom.Element element, _Style style) {
    for (final node in element.nodes) {
      walk(node, style);
    }
  }

  void walk(dom.Node node, _Style style) {
    if (node is dom.Text) {
      _write(node.text.replaceAll('\u00A0', ' '), style);
      return;
    }
    if (node is! dom.Element) return;

    final tag = node.localName ?? '';
    switch (tag) {
      case 'script':
      case 'style':
      case 'link':
      case 'meta':
        return;
      case 'br':
        flush();
        _nodes.add(const TextNode('\n'));
        return;
      case 'hr':
        flush();
        _nodes.add(const DividerNode());
        return;
      case 'img':
        flush();
        _addImage(node);
        return;
      case 'pre':
        flush();
        _addCode(node, style);
        return;
      case 'blockquote':
        // 顶层 blockquote（引用）由外层 div.quote 处理，这里兜底。
        flush();
        _addQuote(node, style);
        return;
      case 'strong':
      case 'b':
        _walkStyled(node, style.merge(bold: true));
        return;
      case 'em':
      case 'i':
        _walkStyled(node, style.merge(italic: true));
        return;
      case 'font':
        _walkStyled(node, style.merge(
          color: _colorOf(node) ?? style.color,
          size: _sizeOf(node) ?? style.size,
        ));
        return;
      case 'span':
        _walkStyled(node, style.merge(color: _styleColorOf(node) ?? style.color));
        return;
      case 'a':
        _handleAnchor(node, style);
        return;
      case 'div':
        if (_handleDiv(node, style)) return;
        _walkBlock(node, style);
        return;
      case 'p':
      case 'li':
      case 'ul':
      case 'ol':
      case 'dl':
      case 'dd':
      case 'dt':
      case 'table':
      case 'tr':
      case 'td':
      case 'th':
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
      case 'center':
        _walkBlock(node, style);
        return;
      case 'ignore_js_op':
        // 附件包裹：里面有 img 和提示块，提示块要跳过。
        _walkBlock(node, style);
        return;
      default:
        walkChildren(node, style);
    }
  }

  /// 带样式进入子节点，进出都 flush，避免样式串到相邻文本。
  void _walkStyled(dom.Element element, _Style style) {
    flush();
    walkChildren(element, style);
    flush();
  }

  /// 块级元素：前后换行。
  void _walkBlock(dom.Element element, _Style style) {
    flush();
    walkChildren(element, style);
    flush();
  }

  /// 处理 `div`。返回 true 表示已经消费掉，不再下钻。
  bool _handleDiv(dom.Element node, _Style style) {
    final classes = node.classes;

    if (classes.contains('quote')) {
      flush();
      final quote = node.querySelector('blockquote');
      _addQuote(quote ?? node, style);
      return true;
    }
    if (classes.contains('blockcode')) {
      flush();
      final pre = node.querySelector('pre');
      _addCode(pre ?? node, style);
      return true;
    }
    // 附件提示块（图片信息 / 下载链接），内容由 ImageNode 承载。
    if (classes.contains('tip') || classes.contains('attach_nopermission')) {
      flush();
      return true;
    }
    // 代码块外层容器：`<div style="padding:15px 0;"><div>[Asm] …</div><pre/></div>`
    final pre = node.querySelector('pre');
    if (pre != null && node.querySelector('pre') != null) {
      flush();
      _addCode(pre, style);
      return true;
    }
    if (classes.contains('attachlist') || classes.contains('pattl') || classes.contains('tattl')) {
      flush();
      _addAttachments(node);
      return true;
    }
    return false;
  }

  void _handleAnchor(dom.Element node, _Style style) {
    final href = UrlUtils.absolute(node.attributes['href']);
    final text = HtmlUtils.text(node);

    // 附件下载链接。
    if (href != null && href.contains('mod=attachment')) {
      flush();
      _nodes.add(AttachmentNode(
        name: text.isEmpty ? '附件' : text,
        url: href,
        size: _sizeTextFromTip(node),
      ));
      return;
    }
    // 图片链接（Discuz 会把 img 包在 a 里）。
    if (node.querySelector('img') != null) {
      walkChildren(node, style);
      return;
    }
    if (href == null) {
      walkChildren(node, style);
      return;
    }
    if (text.isEmpty) return;
    flush();
    _nodes.add(LinkNode(text: text, url: href));
  }

  void _addImage(dom.Element node) {
    // Discuz 懒加载会把真地址放在 data-src，src 只是个占位。
    final candidates = <String?>[
      node.attributes['zoomfile'],
      node.attributes['file'],
      node.attributes['data-src'],
      node.attributes['src'],
    ];
    String? pick(bool Function(String) accept) {
      for (final raw in candidates) {
        final abs = UrlUtils.absolute(raw);
        if (abs != null && accept(abs)) return abs;
      }
      return null;
    }

    bool isPlaceholder(String url) =>
        url.contains('/none.gif') || url.endsWith('none.gif');

    // 占位图（none.gif）不能当缩略图用 —— 它是一张 1x1 透明图，
    // 之前把它塞进 thumbUrl，帖子里的图就全变成了空白。
    final real = pick((url) => !isPlaceholder(url));
    if (real == null) return;

    final thumb = pick((url) => !isPlaceholder(url) && url != real);
    _nodes.add(ImageNode(
      url: real,
      thumbUrl: thumb,
      alt: node.attributes['alt'],
    ));
  }

  void _addCode(dom.Element node, _Style style) {
    final raw = node.text.replaceAll('\u00A0', ' ');
    final code = raw.replaceAll(RegExp(r'^\n+|\n+$'), '');
    if (code.trim().isEmpty) return;
    _nodes.add(CodeNode(code, language: _codeLanguage(node)));
  }

  /// `<pre class="brush: asm; gutter: true">` → `asm`。
  static String? _codeLanguage(dom.Element pre) {
    final cls = pre.attributes['class'] ?? '';
    final match = RegExp(r'brush\s*:\s*([\w+#-]+)', caseSensitive: false).firstMatch(cls);
    if (match != null) return match.group(1);
    final lang = pre.attributes['lang'];
    if (lang != null && lang.isNotEmpty) return lang;
    return null;
  }

  void _addQuote(dom.Element node, _Style style) {
    // 引用头：`<font color="#999999"><a href="...">作者 发表于 时间</a></font>`
    String? author;
    String? time;
    String? url;
    final link = node.querySelector('a[href*="goto=findpost"]') ??
        node.querySelector('a[href*="pid="]');
    final headText = link == null ? '' : HtmlUtils.text(link);
    if (headText.isNotEmpty) {
      url = UrlUtils.absolute(link?.attributes['href']);
      final match = RegExp(r'^(.+?)\s*发表于\s*(.+)$').firstMatch(headText);
      if (match != null) {
        author = match.group(1)?.trim();
        time = match.group(2)?.trim();
      } else {
        author = headText;
      }
    }
    // 去掉引用头再取正文。
    final clone = node.clone(true);
    for (final anchor in clone.querySelectorAll('a[href*="goto=findpost"], a[href*="pid="]')) {
      final parent = anchor.parent;
      anchor.remove();
      // 引用头通常整行都是链接，父节点空了就一并去掉。
      if (parent != null && HtmlUtils.text(parent).isEmpty && parent.localName == 'font') {
        parent.remove();
      }
    }
    final text = HtmlUtils.normalize(
      clone.text.replaceAll('\u00A0', ' ').replaceAll(RegExp(r'[ \t]+'), ' '),
    );
    if (text.isEmpty && author == null) return;
    _nodes.add(QuoteNode(text: text, author: author, time: time, url: url));
  }

  /// 非图片附件列表。
  void _addAttachments(dom.Element node) {
    for (final item in node.querySelectorAll('dt, li, p')) {
      final anchor = item.querySelector('a[href*="mod=attachment"]');
      if (anchor == null) continue;
      final name = HtmlUtils.text(anchor);
      final url = UrlUtils.absolute(anchor.attributes['href']);
      if (url == null) continue;
      _nodes.add(AttachmentNode(
        name: name.isEmpty ? '附件' : name,
        url: url,
        size: _sizeTextFromTip(item),
      ));
    }
  }

  /// 从附件提示里取 `(5.25 KB, 下载次数: 1)` 的体积与次数。
  static String? _sizeTextFromTip(dom.Element node) {
    final tip = node.parent?.querySelector('em.xg1');
    final text = tip == null ? '' : HtmlUtils.text(tip);
    final match = RegExp(r'\(([\d.]+\s*[KMG]?B)').firstMatch(text);
    return match?.group(1);
  }

  /// `<font color="#ff00ff">` / `<font color="red">`。
  static String? _colorOf(dom.Element node) {
    final raw = node.attributes['color'];
    if (raw == null || raw.isEmpty) return null;
    return _normalizeColor(raw);
  }

  /// `<span style="color: #369">`。
  static String? _styleColorOf(dom.Element node) => HtmlUtils.styleColor(node);

  static String? _normalizeColor(String raw) {
    final value = raw.trim();
    if (value.startsWith('#')) {
      final hex = value.substring(1);
      if (hex.length == 3) {
        return '#${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}'.toUpperCase();
      }
      if (hex.length == 6) return '#${hex.toUpperCase()}';
      return null;
    }
    final named = _namedColors[value.toLowerCase()];
    return named;
  }

  /// Discuz 模板里常用的命名色。
  static const Map<String, String> _namedColors = {
    'red': '#FF0000',
    'blue': '#0000FF',
    'green': '#008000',
    'orange': '#FFA500',
    'purple': '#800080',
    'magenta': '#FF00FF',
    'fuchsia': '#FF00FF',
    'black': '#000000',
    'white': '#FFFFFF',
    'gray': '#808080',
    'grey': '#808080',
    'silver': '#C0C0C0',
    'yellow': '#FFFF00',
    'teal': '#008080',
    'navy': '#000080',
    'maroon': '#800000',
    'olive': '#808000',
    'lime': '#00FF00',
    'aqua': '#00FFFF',
    'cyan': '#00FFFF',
  };

  /// `<font size="1..7">`，Discuz 的 size 是 1~7 的档位。
  static int? _sizeOf(dom.Element node) {
    final raw = node.attributes['size'];
    if (raw == null) return null;
    final size = int.tryParse(raw.trim());
    if (size == null || size < 1 || size > 7) return null;
    return size;
  }
}
