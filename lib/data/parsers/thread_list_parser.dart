import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 主题列表解析器。
///
/// 同时适配三种列表页（它们的行结构一致，都是 `tbody#normalthread_<tid>`）：
/// * 版块列表 `forum-<fid>-<page>.html`
/// * 导读「最新发表 / 最新回复 / 热门」 `forum.php?mod=guide&view=...`
/// * 我的帖子等 `home.php?mod=space&do=thread`
///
/// 行内关键点：
/// * 标题：`a.xst`（部分页面是 `a.s.xst`）
/// * 分类：`<em>[<a>原创工具</a>]</em>`
/// * 附件/热度/锁帖：标题后的 `<img alt=... title=...>`
/// * 作者时间：`p.res-ti` 里的 `<a>作者</a> • 时间`
/// * 回复/查看：`td.num` 的 `<a class="xi2">回复</a><em>查看</em>`
abstract final class ThreadListParser {
  static ThreadListResult parse(String html) {
    final doc = HtmlUtils.parse(html);
    final threads = <ThreadSummary>[];

    // 版块页用 tbody#normalthread_ / tbody#stickthread_；
    // 导读页用 tbody#normalthread_ 但没有 stickthread。
    for (final tbody in doc.querySelectorAll('tbody[id^="normalthread_"], tbody[id^="stickthread_"]')) {
      final summary = _parseRow(tbody);
      if (summary != null) threads.add(summary);
    }

    // 兜底：部分模板把 id 放在 tr 上。
    if (threads.isEmpty) {
      for (final row in doc.querySelectorAll('tr[id^="normalthread_"], tr[id^="stickthread_"]')) {
        final summary = _parseRow(row);
        if (summary != null) threads.add(summary);
      }
    }

    return ThreadListResult(
      threads: threads,
      page: parsePageInfo(doc),
      forumName: _forumName(doc),
    );
  }

  static ThreadSummary? _parseRow(dom.Element row) {
    final rowId = row.id;
    final isSticky = rowId.startsWith('stickthread_');
    final tidFromId = int.tryParse(rowId.replaceFirst(RegExp(r'^(normal|stick)thread_'), ''));

    final titleAnchor = row.querySelector('a.xst') ?? row.querySelector('th a[href*="thread-"]');
    if (titleAnchor == null) return null;

    final title = HtmlUtils.text(titleAnchor);
    if (title.isEmpty) return null;
    final tid = tidFromId ?? UrlUtils.extractTid(titleAnchor.attributes['href']);
    if (tid == null) return null;

    final th = row.querySelector('th');
    final thText = HtmlUtils.text(th);

    // 分类标签。
    String? typeName;
    final em = th?.querySelector('em');
    if (em != null) {
      final t = HtmlUtils.text(em).replaceAll(RegExp(r'^[\[【]|[\]】]$'), '');
      if (t.isNotEmpty) typeName = t;
    }

    // 悬赏金额。
    int? reward;
    final rewardMatch = RegExp(r'悬赏\s*(\d+)').firstMatch(thText);
    if (rewardMatch != null) reward = int.tryParse(rewardMatch.group(1)!);

    // 标题后的图片标记。
    var hasAttachment = false;
    var isClosed = false;
    var isDigest = false;
    int? heat;
    if (th != null) {
      for (final img in th.querySelectorAll('img')) {
        final alt = img.attributes['alt'] ?? '';
        final imgTitle = img.attributes['title'] ?? '';
        if (alt == 'attachment' || imgTitle == '附件') hasAttachment = true;
        if (alt.contains('lock') || imgTitle.contains('关闭')) isClosed = true;
        if (alt.contains('digest') || imgTitle.contains('精华')) isDigest = true;
        final heatMatch = RegExp(r'热度[:：]\s*(\d+)').firstMatch(imgTitle);
        if (heatMatch != null) heat = int.tryParse(heatMatch.group(1)!);
      }
      final iconTitle = row.querySelector('td.icn a')?.attributes['title'] ?? '';
      if (iconTitle.contains('关闭')) isClosed = true;
    }

    // 作者 / 时间：优先 p.res-ti，其次 td.by 的 cite/em。
    String? author;
    int? authorId;
    String? createTime;
    final resTi = th?.querySelector('p.res-ti');
    if (resTi != null) {
      final authorLink = resTi.querySelector('a');
      if (authorLink != null) {
        author = HtmlUtils.text(authorLink);
        authorId = UrlUtils.extractUid(authorLink.attributes['href']);
      }
      final text = HtmlUtils.text(resTi);
      final timeMatch = RegExp(r'\d{4}-\d{1,2}-\d{1,2}(?:\s+\d{1,2}:\d{2})?').firstMatch(text);
      createTime = timeMatch?.group(0);
    }

    // 回复 / 查看。
    var replies = 0;
    var views = 0;
    final numCell = row.querySelector('td.num');
    if (numCell != null) {
      final replyAnchor = numCell.querySelector('a');
      final replyText = replyAnchor == null ? '' : HtmlUtils.text(replyAnchor);
      final viewText = numCell.querySelector('em') == null ? '' : HtmlUtils.text(numCell.querySelector('em'));
      replies = HtmlUtils.parseCount(replyText) ?? 0;
      views = HtmlUtils.parseCount(viewText) ?? 0;
    }

    // 最后发表：最后一个 td.by 里有 cite + em。
    String? lastPoster;
    String? lastPostTime;
    final byCells = row.querySelectorAll('td.by');
    if (byCells.length >= 2) {
      final last = byCells.last;
      final cite = last.querySelector('cite');
      if (cite != null) {
        lastPoster = HtmlUtils.text(cite);
        if (lastPoster.isEmpty) lastPoster = null;
      }
      final em = last.querySelector('em');
      if (em != null) {
        final text = HtmlUtils.text(em);
        final timeMatch = RegExp(r'\d{4}-\d{1,2}-\d{1,2}(?:\s+\d{1,2}:\d{2})?').firstMatch(text);
        lastPostTime = timeMatch?.group(0);
      }
    } else if (resTi != null) {
      lastPoster = author;
      lastPostTime = createTime;
    }

    // 版块名（导读页有 td.by 里的 forum-N-M.html 链接）。
    String? forumName;
    int? fid;
    for (final by in byCells) {
      final link = by.querySelector('a[href*="forum-"]');
      if (link != null) {
        forumName = HtmlUtils.text(link);
        fid = UrlUtils.extractFid(link.attributes['href']);
        break;
      }
    }

    return ThreadSummary(
      tid: tid,
      title: title,
      fid: fid,
      forumName: forumName,
      author: author,
      authorId: authorId,
      typeName: typeName,
      createTime: createTime,
      lastPoster: lastPoster,
      lastPostTime: lastPostTime,
      replies: replies,
      views: views,
      isSticky: isSticky,
      isDigest: isDigest,
      hasAttachment: hasAttachment,
      isClosed: isClosed,
      reward: reward,
      heat: heat,
    );
  }

  /// 解析分页：`<div class="pg"><strong>1</strong><a>2</a>…<a class="last">... 176</a>`
  /// 以及 `<span title="共 271 页">`。
  static PageInfo parsePageInfo(dom.Document doc) {
    final pg = doc.querySelector('div.pg');
    if (pg == null) return const PageInfo();

    int? current;
    final strong = pg.querySelector('strong');
    if (strong != null) current = int.tryParse(HtmlUtils.text(strong));

    int? total;
    final totalSpan = doc.querySelector('span[title*="共"]');
    if (totalSpan != null) {
      final match = RegExp(r'共\s*(\d+)\s*页').firstMatch(totalSpan.attributes['title'] ?? '');
      if (match != null) total = int.tryParse(match.group(1)!);
    }
    if (total == null) {
      final last = pg.querySelector('a.last');
      if (last != null) {
        final match = RegExp(r'(\d+)\s*$').firstMatch(HtmlUtils.text(last));
        if (match != null) total = int.tryParse(match.group(1)!);
      }
    }
    // 所有页码链接里取最大值。
    if (total == null) {
      for (final a in pg.querySelectorAll('a')) {
        final text = HtmlUtils.text(a);
        final n = int.tryParse(text);
        if (n != null && (total == null || n > total)) total = n;
      }
    }

    return PageInfo(current: current ?? 1, total: (total ?? 1).clamp(1, 100000));
  }

  /// 版块页标题：`<title>『原创发布区』 - 吾爱破解 - 52pojie.cn</title>`。
  static String? _forumName(dom.Document doc) {
    final title = doc.querySelector('title')?.text ?? '';
    if (title.isEmpty) return null;
    final first = title.split(' - ').first.trim();
    if (first.isEmpty || first == '吾爱破解' || first.startsWith('导读')) return null;
    return first;
  }
}
