import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 门户首页解析器（`portal.php`）。
///
/// 门户由 DIY 模块拼成，每个块形如：
/// `<div id="portal_block_84"><div class="blocktitle title"><span class=titletext>最新公告</span></div>
///  <div id="portal_block_84_content" class="dxb_bc">…<li><a href="thread-1-1-1.html" title="完整标题">截断标题</a></li>…`
///
/// 关键点：列表里的链接文字常被截断，**完整标题在 `title` 属性里**。
/// 没有 `title` 的块（如带缩略图的块）按结构取 `a` 文本 + 摘要。
abstract final class PortalParser {
  static List<PortalBlock> parse(String html) {
    final doc = HtmlUtils.parse(html);
    final blocks = <PortalBlock>[];

    for (final block in doc.querySelectorAll('div[id^="portal_block_"]')) {
      final id = block.id;
      // 跳过 `_content` 子节点（它们也匹配前缀）。
      if (id.endsWith('_content')) continue;

      final title = HtmlUtils.text(block.querySelector('span.titletext, .blocktitle'));
      if (title.isEmpty) continue;

      final content = block.querySelector('div[id\$="_content"]') ?? block;
      final items = _parseItems(content);
      if (items.isEmpty) continue;
      blocks.add(PortalBlock(title: title, items: items));
    }

    // 兜底：`div.xbs` 结构（部分模板不带 portal_block 前缀）。
    if (blocks.isEmpty) {
      for (final block in doc.querySelectorAll('div.block.move-span')) {
        final title = HtmlUtils.text(block.querySelector('span.titletext'));
        if (title.isEmpty) continue;
        final items = _parseItems(block);
        if (items.isNotEmpty) blocks.add(PortalBlock(title: title, items: items));
      }
    }
    return blocks;
  }

  static List<PortalItem> _parseItems(dom.Element container) {
    final items = <PortalItem>[];
    final seen = <String>{};

    for (final anchor in container.querySelectorAll('a[href*="thread-"]')) {
      final href = UrlUtils.absolute(anchor.attributes['href']);
      if (href == null) continue;
      final tid = UrlUtils.extractTid(href);

      // 完整标题优先取 title 属性（列表里显示的是截断文本）。
      final attrTitle = HtmlUtils.normalize(anchor.attributes['title'] ?? '');
      final text = HtmlUtils.text(anchor);
      final title = attrTitle.isNotEmpty ? attrTitle : text;
      if (title.isEmpty) continue;

      final key = tid?.toString() ?? href;
      if (!seen.add(key)) continue;

      items.add(PortalItem(
        title: title,
        url: href,
        tid: tid,
        summary: _summaryOf(anchor),
      ));
    }
    return items;
  }

  /// 带缩略图的块里，摘要紧跟在 `<a>` 后面的 `<p>` / 兄弟节点。
  static String? _summaryOf(dom.Element anchor) {
    final item = anchor.parent;
    if (item == null) return null;
    final p = item.querySelector('p');
    if (p == null) return null;
    final text = HtmlUtils.text(p);
    if (text.isEmpty || text == HtmlUtils.text(anchor)) return null;
    return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  }
}
