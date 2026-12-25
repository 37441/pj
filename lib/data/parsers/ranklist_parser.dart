import 'package:html/dom.dart' as dom;

import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 排行榜解析器（`misc.php?mod=ranklist&type=thread|member&view=...&orderby=...`）。
///
/// 两种布局：
/// * 主题榜 `type=thread`：`<div class="tl"><table>` 行里
///   `td.icn`（排名图片或数字）/ `th>a`（标题）/ `td.frm>a`（版块）/
///   `td.by`（cite 作者 + em 时间）/ 最后一个 td 的 `a.xi2`（数值）。
/// * 用户榜 `type=member`：`<div class="xld"><dl class="bbda">` 里
///   `dd.ranknum`（排名）/ `dd.avt img`（头像）/ `dt>a`（用户名，注意
///   第一个 dt 是"串个门/打招呼"操作区，要跳过）/ `dd p a`（数值）。
abstract final class RanklistParser {
  static RankResult parse(String html) {
    final doc = HtmlUtils.parse(html);
    final tabs = _parseTabs(doc);
    final title = HtmlUtils.normalize(doc.querySelector('h1.mt')?.text ?? '');

    final threadRows = doc.querySelectorAll('div.tl tr');
    if (threadRows.isNotEmpty) {
      final entries = <RankEntry>[];
      var fallbackRank = 0;
      for (final row in threadRows) {
        if (row.classes.contains('th')) continue;
        final entry = _parseThreadRow(row, ++fallbackRank);
        if (entry != null) entries.add(entry);
      }
      if (entries.isNotEmpty) {
        return RankResult(title: title, entries: entries, tabs: tabs);
      }
    }

    final memberItems = doc.querySelectorAll('div.xld dl');
    final entries = <RankEntry>[];
    var fallbackRank = 0;
    for (final item in memberItems) {
      final entry = _parseMemberItem(item, ++fallbackRank);
      if (entry != null) entries.add(entry);
    }
    return RankResult(title: title, entries: entries, tabs: tabs);
  }

  /// 视图/时间范围页签。
  ///
  /// 主题榜页签：`ul.tb li a`（回复/查看/分享/收藏/热度排行）；
  /// 时间范围：`p#before a`（本周/本月/今日/全部）。
  /// 用户榜页签：`ul.tb li a`（发帖数/在线时间/…）。
  static List<RankTab> _parseTabs(dom.Document doc) {
    final tabs = <RankTab>[];
    final seen = <String>{};

    void addFrom(dom.Element? container) {
      if (container == null) return;
      for (final a in container.querySelectorAll('a[href*="ranklist"]')) {
        final href = a.attributes['href'] ?? '';
        final query = _queryOf(href);
        if (query == null) continue;
        final label = HtmlUtils.text(a);
        if (label.isEmpty) continue;
        if (seen.add(query)) tabs.add(RankTab(query: query, label: label));
      }
    }

    addFrom(doc.querySelector('ul.tb'));
    addFrom(doc.querySelector('p#before'));
    // 时间范围与视图用同一个 <p id=before>，这里把"视图"和"时间"分开保留。
    return tabs;
  }

  static String? _queryOf(String href) {
    final index = href.indexOf('?');
    if (index < 0) return null;
    final query = href.substring(index + 1).replaceAll('&amp;', '&');
    return query.isEmpty ? null : query;
  }

  static RankEntry? _parseThreadRow(dom.Element row, int fallbackRank) {
    final titleLink = row.querySelector('th a[href*="thread-"]');
    if (titleLink == null) return null;
    final title = HtmlUtils.text(titleLink);
    if (title.isEmpty) return null;
    final href = UrlUtils.absolute(titleLink.attributes['href']);

    final rank = _rankOf(row.querySelector('td.icn')) ?? fallbackRank;

    String? forumName;
    int? fid;
    final frm = row.querySelector('td.frm a');
    if (frm != null) {
      forumName = HtmlUtils.text(frm);
      fid = UrlUtils.extractFid(frm.attributes['href']);
    }

    String? author;
    int? authorId;
    String? time;
    final by = row.querySelector('td.by');
    if (by != null) {
      final cite = by.querySelector('cite a');
      if (cite != null) {
        author = HtmlUtils.text(cite);
        authorId = UrlUtils.extractUid(cite.attributes['href']);
      }
      final em = by.querySelector('em');
      if (em != null) time = HtmlUtils.text(em);
    }

    String? value;
    final cells = row.querySelectorAll('td');
    if (cells.isNotEmpty) {
      final valueCell = cells.last;
      final link = valueCell.querySelector('a');
      value = HtmlUtils.text(link ?? valueCell);
      if (value.isEmpty) value = null;
    }

    return RankEntry(
      rank: rank,
      title: title,
      url: href,
      tid: UrlUtils.extractTid(href),
      uid: authorId,
      forumName: forumName ?? (fid == null ? null : '版块 $fid'),
      author: author,
      time: time,
      value: value,
    );
  }

  static RankEntry? _parseMemberItem(dom.Element item, int fallbackRank) {
    final rank = _rankOf(item.querySelector('dd.ranknum')) ?? fallbackRank;

    String? avatar;
    final avatarImg = item.querySelector('dd.avt img');
    if (avatarImg != null) avatar = UrlUtils.absolute(avatarImg.attributes['src']);

    // 用户名：`dt` 里排除 `dt.y`（那里面是"串个门/发消息"操作）。
    String? name;
    int? uid;
    for (final dt in item.querySelectorAll('dt')) {
      if (dt.classes.contains('y')) continue;
      final link = dt.querySelector('a[href*="uid="]') ?? dt.querySelector('a');
      if (link == null) continue;
      final text = HtmlUtils.text(link);
      if (text.isEmpty) continue;
      name = text;
      uid = UrlUtils.extractUid(link.attributes['href']);
      break;
    }
    if (name == null) return null;

    // 数值：`<dd><p>[头衔] 积分数: 256354</p></dd>` / `<dd><p>帖子数: 51165</p></dd>`。
    // 冒号前的汉字是项目名（积分数/帖子数/在线时间…），冒号后是数值。
    String? value;
    String? label;
    final statText = HtmlUtils.normalize(item.querySelector('dd p')?.text ?? '');
    if (statText.isNotEmpty) {
      final match = RegExp(r'([\u4e00-\u9fa5]+)\s*[:：]\s*([0-9][0-9,\.]*)')
          .firstMatch(statText);
      if (match != null) {
        label = match.group(1);
        value = match.group(2);
      } else {
        final numMatch = RegExp(r'[0-9][0-9,\.]*').firstMatch(statText);
        if (numMatch != null) value = numMatch.group(0);
      }
    }

    return RankEntry(
      rank: rank,
      title: name,
      uid: uid,
      value: value,
      avatar: avatar,
      forumName: label,
      url: uid == null ? null : UrlUtils.spaceUrl(uid),
    );
  }

  /// 排名：前 3 名一般是 `<img alt="1" src="rank_1.gif">`，后面是纯文本数字。
  static int? _rankOf(dom.Element? cell) {
    if (cell == null) return null;
    final img = cell.querySelector('img');
    if (img != null) {
      final alt = int.tryParse(img.attributes['alt'] ?? '');
      if (alt != null) return alt;
      final srcMatch = RegExp(r'rank_(\d+)').firstMatch(img.attributes['src'] ?? '');
      if (srcMatch != null) return int.tryParse(srcMatch.group(1)!);
    }
    return int.tryParse(RegExp(r'\d+').firstMatch(HtmlUtils.text(cell))?.group(0) ?? '');
  }
}
