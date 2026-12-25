import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 首页版块索引解析器（`forum.php` 首页）。
///
/// 结构：每个分区是
/// `<div id="category_N">` 前面的 `<h2><a href="forum.php?gid=N">分区名</a></h2>`，
/// 里面 `<table class="fl_tb">`，每行一个版块：
/// * `<h2><a style="color:...">版块名</a><em title="今日"> (159)</em></h2>`
/// * `<td class="fl_i"><span title="13535">1万</span> / <span title="2871148">287万</span></td>`
/// * 最后发表：`<a href="...tid=2142871...">标题</a> <cite>时间 <a>作者</a></cite>`
abstract final class ForumIndexParser {
  static List<ForumGroup> parse(String html) {
    final doc = HtmlUtils.parse(html);
    final groups = <ForumGroup>[];

    for (final category in doc.querySelectorAll('div[id^="category_"]')) {
      final id = category.id;
      final gid = int.tryParse(id.replaceFirst('category_', '')) ?? 0;
      if (gid == 0) continue;

      final name = _groupName(category);
      final boards = <ForumBoard>[];

      for (final table in category.querySelectorAll('table.fl_tb')) {
        for (final row in table.querySelectorAll('tr')) {
          final board = _parseRow(row);
          if (board != null) boards.add(board);
        }
      }
      if (boards.isEmpty) continue;
      groups.add(ForumGroup(gid: gid, name: name, boards: boards));
    }
    return groups;
  }

  /// 分区标题在 `category_N` 之前的兄弟 `bm_h` 里：
  /// `<h2><a href="forum.php?gid=1">【 软件安全 】</a></h2>`。
  static String _groupName(dom.Element category) {
    // 分区标题在 category 紧邻的前一个兄弟节点里：
    // <div class="bm bmw cl"><div class="bm_h cl"><h2><a href="forum.php?gid=49">【 病毒分析 】</a></h2>…
    // <div id="category_49">…
    // 以前往 parent.parent 找，会扫到整页第一个 h2，所有分组都成了「软件安全」。
    dom.Element? node = category.previousElementSibling;
    while (node != null) {
      final anchor = node.localName == 'h2'
          ? node.querySelector('a[href*="gid="]')
          : node.querySelector('h2 a[href*="gid="]');
      if (anchor != null) {
        final text = HtmlUtils.text(anchor);
        if (text.isNotEmpty) return text;
      }
      node = node.previousElementSibling;
    }
    // 兜底：同一分区容器（父节点）内，当前 category 之前的第一个 gid 标题。
    final siblings = category.parent?.children;
    if (siblings == null) return '';
    for (final sibling in siblings) {
      if (identical(sibling, category)) break;
      for (final a in sibling.querySelectorAll('a[href*="gid="]')) {
        final text = HtmlUtils.text(a);
        if (text.isNotEmpty) return text;
      }
      if (sibling.localName == 'a' && (sibling.attributes['href'] ?? '').contains('gid=')) {
        final text = HtmlUtils.text(sibling);
        if (text.isNotEmpty) return text;
      }
    }
    return '';
  }

  static ForumBoard? _parseRow(dom.Element row) {
    final h2 = row.querySelector('h2');
    if (h2 == null) return null;
    final anchor = h2.querySelector('a[href*="forum-"]') ?? h2.querySelector('a');
    if (anchor == null) return null;
    final href = anchor.attributes['href'];
    final fid = UrlUtils.extractFid(href);
    if (fid == null) return null;

    final name = HtmlUtils.text(anchor);
    if (name.isEmpty) return null;

    // 今日帖数：`<em class="xw0 xi1" title="今日"> (159)</em>`
    int? today;
    final em = h2.querySelector('em');
    if (em != null) {
      final numeric = RegExp(r'\d+').firstMatch(HtmlUtils.text(em));
      today = numeric == null ? null : int.tryParse(numeric.group(0)!);
    }

    // 描述 / 子版块 / 版主都在 <p> 里。
    String? description;
    final subBoards = <ForumBoard>[];
    for (final p in row.querySelectorAll('p')) {
      final text = HtmlUtils.text(p);
      if (text.startsWith('◇') || p.querySelector('.xg2') != null) {
        description = text;
        continue;
      }
      if (text.startsWith('子版块')) {
        for (final a in p.querySelectorAll('a[href*="forum-"]')) {
          final subFid = UrlUtils.extractFid(a.attributes['href']);
          final subName = HtmlUtils.text(a);
          if (subFid != null && subName.isNotEmpty) {
            subBoards.add(ForumBoard(fid: subFid, name: subName, color: HtmlUtils.styleColor(a)));
          }
        }
      }
    }

    // 主题/帖数：`<td class="fl_i">` 里两个 `<span>`，title 是精确值。
    int? threadCount;
    int? postCount;
    final stats = row.querySelector('td.fl_i');
    if (stats != null) {
      final spans = stats.querySelectorAll('span[title]');
      if (spans.isNotEmpty) {
        threadCount = int.tryParse(spans[0].attributes['title'] ?? '') ??
            HtmlUtils.parseCount(HtmlUtils.text(spans[0]));
      }
      if (spans.length > 1) {
        postCount = int.tryParse(spans[1].attributes['title'] ?? '') ??
            HtmlUtils.parseCount(HtmlUtils.text(spans[1]));
      }
    }

    // 最后发表。
    String? lastThreadTitle;
    String? lastPoster;
    String? lastPostTime;
    final last = row.querySelector('td.fl_by');
    if (last != null) {
      final titleLink = last.querySelector('a[href*="tid="]') ?? last.querySelector('a.xi2');
      if (titleLink != null) {
        final t = HtmlUtils.text(titleLink);
        if (t.isNotEmpty) lastThreadTitle = t;
      }
      final cite = last.querySelector('cite');
      if (cite != null) {
        final text = HtmlUtils.text(cite);
        final timeMatch = RegExp(r'\d{4}-\d{1,2}-\d{1,2}(?:\s+\d{1,2}:\d{2})?').firstMatch(text);
        lastPostTime = timeMatch?.group(0);
        final poster = cite.querySelector('a');
        lastPoster = poster == null ? null : HtmlUtils.text(poster);
      }
    }

    return ForumBoard(
      fid: fid,
      name: name,
      description: description,
      todayCount: today,
      threadCount: threadCount,
      postCount: postCount,
      lastThreadTitle: lastThreadTitle,
      lastPoster: lastPoster,
      lastPostTime: lastPostTime,
      subBoards: subBoards,
      color: HtmlUtils.styleColor(anchor),
    );
  }
}
