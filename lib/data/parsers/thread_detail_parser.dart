import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';
import 'post_content_parser.dart';
import 'thread_list_parser.dart';

/// 帖子详情页解析器（`thread-<tid>-<page>-1.html`）。
///
/// 结构：
/// * 标题：`h1.ts` 里 `<span id="thread_subject">`
/// * 统计：页面顶部 `div.hm.ptn` → `查看: <span class="xi1">53784</span>` / `回复:`
/// * 每层楼：`<div id="post_<pid>">` → `<table id="pid<pid>" class="plhin">`
///   - 左侧 `td.pls`：作者 `div.authi a.xw1`、uid、头像 `div.avatar img`
///   - 右侧 `td.plc`：楼层 `a[id^="postnum"]`、时间 `em[id^="authorposton"]`、
///     正文 `td.t_f#postmessage_<pid>`、评分 `dl.rate`
/// * 分页：`div.pg`（同主题列表）。
abstract final class ThreadDetailParser {
  static ThreadDetail parse(String html, {int? fallbackTid}) {
    final doc = HtmlUtils.parse(html);

    final title = HtmlUtils.text(doc.querySelector('#thread_subject')) ;
    final h1 = HtmlUtils.text(doc.querySelector('h1.ts'));
    final resolvedTitle = title.isNotEmpty ? title : h1;

    final tid = fallbackTid ?? _tidFromPage(doc);
    final page = ThreadListParser.parsePageInfo(doc);

    // 统计：页面顶部的 `div.hm.ptn` 第一块（查看/回复）。
    int? views;
    int? replies;
    final stat = doc.querySelector('#postlist div.hm.ptn') ?? doc.querySelector('div.hm.ptn');
    if (stat != null) {
      final spans = stat.querySelectorAll('span.xi1');
      final texts = spans.map(HtmlUtils.text).toList();
      if (texts.length >= 2) {
        views = HtmlUtils.parseCount(texts[0]);
        replies = HtmlUtils.parseCount(texts[1]);
      }
    }

    // 面包屑里的版块名与 fid。
    String? forumName;
    int? fid;
    final breadcrumbLinks = doc.querySelectorAll('#pt a[href*="forum-"]');
    if (breadcrumbLinks.isNotEmpty) {
      final last = breadcrumbLinks.last;
      forumName = HtmlUtils.text(last);
      fid = UrlUtils.extractFid(last.attributes['href']);
    }

    // 主题分类：`<a ...>原创工具</a>` 在标题附近，取 `em` 里的内容。
    String? typeName;
    final typeAnchor = doc.querySelector('a[href*="filter=typeid"]');
    if (typeAnchor != null) {
      final t = HtmlUtils.text(typeAnchor).replaceAll(RegExp(r'^[\[【]|[\]】]$'), '');
      if (t.isNotEmpty) typeName = t;
    }

    // 热度 / 评价指数：页面里是图标 + title，如
    // `<img src="hot_3.gif" title="热度: 3472">`、`<img title="评价指数 77">`。
    int? heat;
    int? ratingIndex;
    for (final img in doc.querySelectorAll('img[title]')) {
      final title = img.attributes['title'] ?? '';
      final hot = RegExp(r'热度[:：]\s*(\d+)').firstMatch(title);
      if (hot != null) heat = int.tryParse(hot.group(1)!);
      final rating = RegExp(r'评价指数\s*(\d+)').firstMatch(title);
      if (rating != null) ratingIndex = int.tryParse(rating.group(1)!);
    }
    // 兜底：纯文本形式。
    if (heat == null) {
      final textMatch = RegExp(r'热度[:：]\s*(\d+)')
          .firstMatch(HtmlUtils.normalize(doc.body?.text ?? ''));
      if (textMatch != null) heat = int.tryParse(textMatch.group(1)!);
    }

    final isClosed = doc.querySelector('div.locked') != null ||
        doc.querySelector('span.locked') != null ||
        (doc.querySelector('#quickreply') == null && _hasClosedNotice(doc));

    final posts = <Post>[];
    final nodes = doc.querySelectorAll('div[id^="post_"]');
    for (final node in nodes) {
      final post = _parsePost(node);
      if (post != null) posts.add(post);
    }

    String? author;
    int? authorId;
    if (posts.isNotEmpty) {
      author = posts.first.author;
      authorId = posts.first.authorId;
    }

    return ThreadDetail(
      tid: tid ?? 0,
      title: resolvedTitle,
      posts: posts,
      page: page,
      fid: fid,
      forumName: forumName,
      typeName: typeName,
      views: views,
      replies: replies,
      author: author,
      authorId: authorId,
      heat: heat,
      ratingIndex: ratingIndex,
      isClosed: isClosed,
    );
  }

  static bool _hasClosedNotice(dom.Document doc) {
    final text = doc.querySelector('#messagetext, .alert_info')?.text ?? '';
    return text.contains('已关闭') || text.contains('无法回复');
  }

  static int? _tidFromPage(dom.Document doc) {
    // 首选 canonical：`<link rel="canonical" href=".../thread-2095375-1-1.html">`
    // 页面里其它 `thread-xxx.html` 链接（侧栏、推荐位）会指向别的帖子，不能拿来判断。
    final canonical = doc.querySelector('link[rel="canonical"]');
    final fromCanonical = UrlUtils.extractTid(canonical?.attributes['href']);
    if (fromCanonical != null) return fromCanonical;

    final tidInput = doc.querySelector('input[name="tid"]');
    final fromInput = int.tryParse(tidInput?.attributes['value'] ?? '');
    if (fromInput != null) return fromInput;

    // 再退到「上一主题/下一主题」里的 tid，它们一定是当前帖。
    final nav = doc.querySelector('a[href*="goto=nextoldset"], a[href*="goto=nextnewset"]');
    final fromNav = UrlUtils.extractTid(nav?.attributes['href']);
    if (fromNav != null) return fromNav;

    // 最后才用面包屑最后一项。
    final crumbs = doc.querySelectorAll('#pt a[href*="thread-"]');
    if (crumbs.isNotEmpty) return UrlUtils.extractTid(crumbs.last.attributes['href']);
    return null;
  }

  static Post? _parsePost(dom.Element node) {
    final pid = int.tryParse(node.id.replaceFirst('post_', ''));
    if (pid == null) return null;

    final table = node.querySelector('table[id^="pid"]') ?? node;
    final left = table.querySelector('td.pls');
    final right = table.querySelector('td.plc');

    // 作者：左侧 `div.authi a.xw1`，找不到就用右侧 `span.res-author a`。
    String author = '';
    int? authorId;
    String? avatar;
    var online = false;

    if (left != null) {
      final nameLink = left.querySelector('div.authi a.xw1') ?? left.querySelector('div.authi a');
      if (nameLink != null) {
        author = HtmlUtils.text(nameLink);
        authorId = UrlUtils.extractUid(nameLink.attributes['href']);
      }
      final avatarImg = left.querySelector('div.avatar img');
      if (avatarImg != null) {
        avatar = UrlUtils.absolute(avatarImg.attributes['src']);
      }
      final onlineImg = left.querySelector('img.authicn');
      online = (onlineImg?.attributes['src'] ?? '').contains('online_member');
    }

    if (right != null) {
      final resAuthor = right.querySelector('span.res-author a');
      if (author.isEmpty && resAuthor != null) {
        author = HtmlUtils.text(resAuthor);
        authorId ??= UrlUtils.extractUid(resAuthor.attributes['href']);
      }
    }
    if (author.isEmpty) author = '匿名';

    // 楼层标签：`<a id="postnum123">楼主</a>` / `推荐` / `来自 #` / `3#`。
    String? floorLabel;
    final floorAnchor = right?.querySelector('a[id^="postnum"]');
    if (floorAnchor != null) {
      floorLabel = HtmlUtils.text(floorAnchor);
    }
    final floor = _parseFloor(floorLabel);

    // 发布时间：`<em id="authorposton123">发表于 2026-12-21 12:22</em>`。
    String? time;
    final timeEl = right?.querySelector('em[id^="authorposton"]') ?? right?.querySelector('div.authi em');
    if (timeEl != null) {
      final raw = HtmlUtils.text(timeEl);
      time = raw.replaceFirst(RegExp(r'^发表于\s*'), '').trim();
      if (time.isEmpty) time = null;
    }

    // 正文。
    final message = right?.querySelector('td.t_f[id^="postmessage_"], td[id^="postmessage_"]');
    final nodes = PostContentParser.parse(message);

    // 评分摘要。
    int? rateCount;
    String? rateText;
    final rate = right?.querySelector('dl.rate, table.ratl');
    if (rate != null) {
      final text = HtmlUtils.normalize(rate.text);
      final countMatch = RegExp(r'参与人数\s*(\d+)').firstMatch(text);
      if (countMatch != null) rateCount = int.tryParse(countMatch.group(1)!);
      final parts = <String>[];
      final itemPattern = RegExp(r'(吾爱币|热心值|贡献|技术值|吾爱分)\s*([+-]\d+)');
      for (final m in itemPattern.allMatches(text)) {
        parts.add('${m.group(1)} ${m.group(2)}');
      }
      if (parts.isNotEmpty) rateText = parts.join(' / ');
    }

    final isOp = floorLabel != null && floorLabel.contains('楼主');

    return Post(
      pid: pid,
      author: author,
      nodes: nodes,
      authorId: authorId,
      avatar: avatar,
      time: time,
      floor: floor,
      isOp: isOp,
      rateCount: rateCount,
      rateText: rateText,
      online: online,
    );
  }

  /// `3#` → 3；`楼主`/`推荐`/`来自 #`/`置顶回复` → null。
  static int? _parseFloor(String? label) {
    if (label == null) return null;
    final match = RegExp(r'^(\d+)\s*#?$').firstMatch(label.trim());
    if (match != null) return int.tryParse(match.group(1)!);
    return null;
  }
}
