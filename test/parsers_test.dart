import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pj52/core/network/forum_http_client.dart';

import 'package:pj52/core/utils/gbk_text.dart';
import 'package:pj52/data/models/models.dart';
import 'package:pj52/data/parsers/account_parser.dart';
import 'package:pj52/data/parsers/forum_index_parser.dart';
import 'package:pj52/data/parsers/portal_parser.dart';
import 'package:pj52/data/parsers/post_content_parser.dart';
import 'package:pj52/data/parsers/ranklist_parser.dart';
import 'package:pj52/data/parsers/thread_detail_parser.dart';
import 'package:pj52/data/parsers/thread_list_parser.dart';

/// 用真实抓取的页面做回归测试。
///
/// fixture 是**原始 GBK 字节**，走 [GbkText.decode] 解码 —— 顺带验证解码链路，
/// 而不是直接塞 UTF-8 字符串掩盖编码问题。
String loadFixture(String name) {
  final file = File('test/fixtures/$name');
  if (!file.existsSync()) {
    throw StateError('缺少 fixture: ${file.path}');
  }
  final bytes = file.readAsBytesSync();
  return GbkText.decode(bytes, contentType: 'text/html; charset=gbk');
}

void main() {
  group('GBK 解码', () {
    test('按 charset 头解码真实页面', () {
      final html = loadFixture('forum_index.html.gbk');
      expect(html, contains('吾爱破解'));
      expect(html, contains('<meta charset="gbk" />'));
      // 没有乱码替换字符
      expect(html.contains('\uFFFD'), isFalse);
    });

    test('GBK 查询串编码', () {
      // 「脱壳」的 GBK 编码是 CD D1 BF C7
      expect(GbkText.encodeQueryComponent('脱壳'), '%CD%D1%BF%C7');
      // ASCII 与空格
      expect(GbkText.encodeQueryComponent('a b'), 'a+b');
    });

    test('没有 charset 时按 UTF-8 兜底', () {
      expect(GbkText.decode(const [0xE4, 0xB8, 0xAD]), '中');
    });

    test('畸形字节不抛异常', () {
      expect(() => GbkText.decode(const [0x41, 0xFF, 0xFE, 0x42]), returnsNormally);
    });
  });

  group('首页版块解析', () {
    final groups = ForumIndexParser.parse(loadFixture('forum_index.html.gbk'));

    test('解析出多个分区与版块', () {
      expect(groups, isNotEmpty);
      final boardCount = groups.fold<int>(0, (sum, g) => sum + g.boards.length);
      expect(boardCount, greaterThanOrEqualTo(12), reason: '首页版块数应大于等于 12，实际 $boardCount');
    });

    test('分区名非空且带【】', () {
      final named = groups.where((g) => g.name.isNotEmpty).toList();
      expect(named, isNotEmpty);
      expect(named.any((g) => g.name.contains('软件安全')), isTrue,
          reason: '实际分区名: ${groups.map((g) => g.name).toList()}');
    });

    test('原创发布区 fid=2 字段完整', () {
      final all = groups.expand((g) => g.boards).toList();
      final board = all.firstWhere((b) => b.fid == 2, orElse: () => all.first);
      expect(board.name, contains('原创发布'));
      expect(board.threadCount, isNotNull);
      expect(board.threadCount, greaterThan(1000));
      expect(board.postCount, isNotNull);
      expect(board.postCount, greaterThan(board.threadCount!));
    });

    test('版块 fid 唯一', () {
      final all = groups.expand((g) => g.boards).map((b) => b.fid).toList();
      expect(all.toSet().length, all.length);
    });
  });

  group('主题列表解析', () {
    final result = ThreadListParser.parse(loadFixture('forum_display_fid2.html.gbk'));

    test('解析出主题与分页', () {
      expect(result.threads, isNotEmpty);
      expect(result.page.total, greaterThan(1));
      expect(result.page.current, 1);
      expect(result.forumName, contains('原创发布'));
    });

    test('置顶帖被标记', () {
      final sticky = result.threads.where((t) => t.isSticky).toList();
      expect(sticky, isNotEmpty, reason: '版块首页应有置顶帖');
    });

    test('普通主题字段完整', () {
      final normal = result.threads.where((t) => !t.isSticky).toList();
      expect(normal, isNotEmpty);
      final first = normal.first;
      expect(first.tid, greaterThan(0));
      expect(first.title, isNotEmpty);
      expect(first.title.contains('\n'), isFalse);
      expect(first.replies, greaterThanOrEqualTo(0));
      expect(first.views, greaterThan(0));
    });

    test('tid 不重复', () {
      final tids = result.threads.map((t) => t.tid).toList();
      expect(tids.toSet().length, tids.length);
    });
  });

  group('导读页解析', () {
    final result = ThreadListParser.parse(loadFixture('guide_newthread.html.gbk'));

    test('最新发表列表非空', () {
      expect(result.threads, isNotEmpty);
      expect(result.threads.first.title, isNotEmpty);
    });

    test('带版块名', () {
      final withForum = result.threads.where((t) => t.forumName != null).toList();
      expect(withForum, isNotEmpty, reason: '导读页每行应能取到版块名');
    });
  });

  group('帖子详情解析', () {
    test('图片占位图 none.gif 不被当作图片节点', () {
      // Discuz 懒加载：src 是 none.gif，真地址在 zoomfile/file。
      const html = '<div class="t_f">'
          '<img aid="1" src="https://static.52pojie.cn/static/image/common/none.gif" '
          'zoomfile="https://attach.52pojie.cn/forum/a.png" file="https://attach.52pojie.cn/forum/a.png" />'
          '</div>';
      final nodes = PostContentParser.parseHtml(html);
      final images = nodes.whereType<ImageNode>().toList();
      expect(images.length, 1);
      expect(images.first.url, 'https://attach.52pojie.cn/forum/a.png');
      // 缩略图不能是 none.gif，否则页面上是空白
      expect(images.first.thumbUrl, isNot(contains('none.gif')));
    });

    final detail = ThreadDetailParser.parse(loadFixture('thread_detail.html.gbk'));

    test('标题与 tid', () {
      expect(detail.title, isNotEmpty);
      expect(detail.tid, 2095375);
      expect(detail.forumName, contains('原创发布'));
      expect(detail.fid, 2);
    });

    test('楼层与首楼', () {
      expect(detail.posts.length, greaterThan(5));
      final op = detail.posts.first;
      expect(op.isOp, isTrue);
      expect(op.author, isNotEmpty);
      expect(op.author, isNot('匿名'));
      expect(op.authorId, isNotNull);
      expect(op.time, isNotNull);
      expect(op.nodes, isNotEmpty);
    });

    test('正文节点结构正确', () {
      final op = detail.posts.first;
      final text = op.plainText;
      expect(text.length, greaterThan(50));

      // 该帖含代码块与图片，验证节点类型覆盖
      final hasCode = op.nodes.any((n) => n is CodeNode);
      final hasImage = op.nodes.any((n) => n is ImageNode);
      expect(hasCode || hasImage, isTrue, reason: '首楼应至少有代码块或图片');

      // 图片必须是绝对 https 地址
      for (final node in op.nodes.whereType<ImageNode>()) {
        expect(node.url.startsWith('https://'), isTrue, reason: node.url);
      }
    });

    test('统计与分页', () {
      expect(detail.views, isNotNull);
      expect(detail.views, greaterThan(0));
      expect(detail.replies, isNotNull);
      expect(detail.page.total, greaterThan(1));
      expect(detail.heat, isNotNull);
      expect(detail.ratingIndex, isNotNull);
    });

    test('楼层不重复', () {
      final pids = detail.posts.map((p) => p.pid).toList();
      expect(pids.toSet().length, pids.length);
    });

    test('作者名不含标签残留', () {
      for (final post in detail.posts) {
        expect(post.author.contains('<'), isFalse, reason: post.author);
        expect(post.author.contains('&nbsp'), isFalse);
      }
    });
  });

  group('门户页解析', () {
    final blocks = PortalParser.parse(loadFixture('portal_index.html.gbk'));

    test('解析出内容块', () {
      expect(blocks, isNotEmpty);
      expect(blocks.length, greaterThanOrEqualTo(3));
    });

    test('块标题与条目', () {
      final titles = blocks.map((b) => b.title).toList();
      expect(titles.any((t) => t.contains('公告')), isTrue, reason: '实际块标题: $titles');
      for (final block in blocks) {
        expect(block.items, isNotEmpty, reason: '块「${block.title}」无条目');
        for (final item in block.items) {
          expect(item.title, isNotEmpty);
          expect(item.tid, isNotNull);
          expect(item.url, startsWith('https://'));
        }
      }
    });

    test('标题使用 title 属性里的完整文本', () {
      final first = blocks.first.items.first;
      expect(first.title.endsWith('…'), isFalse, reason: '应取完整标题而不是截断文本');
    });
  });

  group('排行榜解析', () {
    test('帖子回复排行', () {
      final result = RanklistParser.parse(loadFixture('ranklist_thread.html.gbk'));
      expect(result.entries, isNotEmpty);
      expect(result.title, contains('帖子'));
      final first = result.entries.first;
      expect(first.rank, 1);
      expect(first.title, isNotEmpty);
      expect(first.tid, isNotNull);
      expect(first.url, startsWith('https://'));
      expect(result.entries.map((e) => e.rank).toSet().length, result.entries.length);
    });

    test('发帖数排行', () {
      final result = RanklistParser.parse(loadFixture('ranklist_member.html.gbk'));
      expect(result.entries, isNotEmpty);
      expect(result.title, contains('用户'));
      final first = result.entries.first;
      expect(first.rank, 1);
      expect(first.title, isNotEmpty);
      expect(first.title, isNot(contains('串个门')), reason: '不能把操作区文字当用户名');
      expect(first.uid, isNotNull);
      expect(first.value, isNotNull);
    });

    test('积分排行（view=credit&orderby=all）', () {
      // 站点用户榜数值写在 `<dd><p>[头衔] 积分数: 256354</p></dd>`，
      // 不能用 dd a 取（dd 里没有链接），否则 value 恒为 null。
      final result = RanklistParser.parse(loadFixture('ranklist_member_credit.html.gbk'));
      expect(result.entries.length, 20);
      expect(result.title, contains('用户'));
      final first = result.entries.first;
      expect(first.rank, 1);
      expect(first.title, 'LCG');
      expect(first.uid, isNotNull);
      expect(first.value, '256354');
      expect(first.forumName, '积分数');
      for (final entry in result.entries) {
        expect(entry.value, isNotNull, reason: '第 ${entry.rank} 名缺少数值');
        expect(RegExp(r'^\d+$').hasMatch(entry.value!), isTrue,
            reason: '第 ${entry.rank} 名数值不是数字: ${entry.value}');
        expect(entry.title, isNot(contains('串个门')));
      }
    });
  });

  group('账号解析', () {
    test('登录表单字段', () {
      final form = AccountParser.parseLoginForm(loadFixture('login_page.html.gbk'));
      expect(form, isNotNull);
      expect(form!.action, contains('loginsubmit=yes'));
      expect(form.formhash, isNotEmpty);
      expect(form.formhash.length, 8);
    });

    test('验证码 hash 从登录表单内部取，不误取找回密码表单的', () {
      // 真实页面里有两个 updateseccode：cS（登录表单）和 cSl4A（找回密码）。
      // 之前取整页第一个且写死 4 位，导致 hash 为 null、needSeccode=false。
      final form = AccountParser.parseLoginForm(loadFixture('login_page.html.gbk'));
      expect(form, isNotNull);
      expect(form!.needSeccode, isTrue);
      expect(form.seccodeHash, 'cS');
    });

    test('短 hash（2 位）也能识别为需要验证码', () {
      const page = '<html><body>'
          '<form id="loginform_abc" name="login" action="member.php?mod=logging&action=login&loginsubmit=yes">'
          '<input type="hidden" name="formhash" value="12345678" />'
          '<script>updateseccode(\'cS\', \'...\', \'member::logging\');</script>'
          '</form></body></html>';
      final form = AccountParser.parseLoginForm(page);
      expect(form, isNotNull);
      expect(form!.seccodeHash, 'cS');
      expect(form.needSeccode, isTrue);
    });

    test('游客页面识别为未登录', () {
      final session = AccountParser.parseSession(loadFixture('forum_index.html.gbk'));
      expect(session.isLoggedIn, isFalse);
    });

    test('登录失败识别验证码', () {
      const errorPage = '<html><body><div id="messagetext" class="alert_error">'
          '<p>抱歉，验证码填写错误</p></div></body></html>';
      final result = AccountParser.parseLoginResult(errorPage, statusCode: 200);
      expect(result.success, isFalse);
      expect(result.needSeccode, isTrue);
      expect(result.message, contains('验证码'));
    });

    test('302 视为登录成功', () {
      final result = AccountParser.parseLoginResult('', statusCode: 302, location: '/');
      expect(result.success, isTrue);
    });

    test('提示页文本提取', () {
      const notice = '<html><body><div id="messagetext" class="alert_info">'
          '<p>您需要先登录才能继续本操作</p></div></body></html>';
      expect(AccountParser.parseNotice(notice), contains('需要先登录'));
    });

    test('签到结果：恭喜 → 成功', () {
      const page = '<html><body><div id="messagetext" class="alert_right">'
          '<p>恭喜，签到成功，获得 2 吾爱币奖励</p></div></body></html>';
      final result = AccountParser.parseSignResult(page);
      expect(result.outcome, SignOutcome.success);
      expect(result.ok, isTrue);
      expect(result.message, contains('恭喜'));
    });

    test('签到结果：不是进行中的任务 → 已签到', () {
      const page = '<html><body><div id="messagetext" class="alert_info">'
          '<p>抱歉，您不是进行中的任务</p></div></body></html>';
      final result = AccountParser.parseSignResult(page);
      expect(result.outcome, SignOutcome.alreadySigned);
      expect(result.ok, isTrue);
    });

    test('签到结果：需要登录 → 登录态失效', () {
      const page = '<html><body><div id="messagetext" class="alert_error">'
          '<p>您需要先登录才能继续本操作</p></div></body></html>';
      final result = AccountParser.parseSignResult(page);
      expect(result.outcome, SignOutcome.notLoggedIn);
      expect(result.ok, isFalse);
    });

    test('签到结果：未知提示或空页 → 失败', () {
      expect(
        AccountParser.parseSignResult(
          '<html><body><div id="messagetext"><p>系统繁忙，请稍后再试</p></div></body></html>',
        ).outcome,
        SignOutcome.failed,
      );
      expect(AccountParser.parseSignResult('<html></html>').outcome, SignOutcome.failed);
    });

    test('用户主页：解析吾爱币等附加积分项', () {
      const page = '<html><body>'
          '<div id="uhd"><h2><span class="xs2">测试用户</span></h2></div>'
          '<ul id="pbbs">'
          '<li>积分: 120</li>'
          '<li>帖子: 34</li>'
          '<li>注册时间: 2020-1-2</li>'
          '<li>最后访问: 2024-5-6</li>'
          '<li>居住地: 北京</li>'
          '<li>威望: 5</li>'
          '<li>吾爱币: 88</li>'
          '<li>贡献值：3</li>'
          '<li>热心值 12</li>'
          '<li>采纳率: 50%</li>'
          '</ul></body></html>';
      final profile = AccountParser.parseUserProfile(page, uid: 42);
      expect(profile, isNotNull);
      expect(profile!.name, '测试用户');
      expect(profile.posts, 34);
      expect(profile.credits, '120');
      expect(profile.registrationTime, '2020-1-2');
      expect(profile.location, '北京');
      expect(profile.extraCredits['吾爱币'], '88');
      expect(profile.extraCredits['贡献值'], '3');
      expect(profile.extraCredits['热心值'], '12');
      expect(profile.extraCredits['采纳率'], '50%');
      expect(profile.extraCredits.containsKey('积分'), isFalse);
      expect(profile.extraCredits.containsKey('帖子'), isFalse);
    });

    test('用户主页：积分不在 #pbbs 时兜底抓吾爱币', () {
      const page = '<html><body>'
          '<div id="uhd"><h2><span class="xs2">某某</span></h2></div>'
          '<div class="pf_l"><span>吾爱币: 66</span> <span>贡献值: 2</span></div>'
          '</body></html>';
      final profile = AccountParser.parseUserProfile(page, uid: 7);
      expect(profile, isNotNull);
      expect(profile!.extraCredits['吾爱币'], '66');
      expect(profile.extraCredits['贡献值'], '2');
    });

    test('用户主页：提示页返回 null', () {
      const page = '<html><body><div id="messagetext"><p>请先登录后才能继续浏览</p></div>'
          '</body></html>';
      expect(AccountParser.parseUserProfile(page, uid: 1), isNull);
    });
  });

  group('Discuz 跳转页识别', () {
    test('正常登录页里的隐藏占位模板不被当成跳转页', () {
      // 真实登录页内嵌了 <div id="main_succeed" style="display:none">
      // 里有「如果您的浏览器没有自动跳转，请点击此链接」。
      // 之前只看文案，导致登录页整个被判成跳转页。
      final html = loadFixture('login_page.html.gbk');
      expect(extractDiscuzRedirect(html), isNull);
    });

    test('真正的跳转页（有 messagelink）被识别', () {
      const html = '<html><body><div id="messagelink">'
          '<p>如果您的浏览器没有自动跳转，请点击此链接</p>'
          '<a href="https://www.52pojie.cn/forum.php">点击这里返回</a>'
          '</div></body></html>';
      final r = extractDiscuzRedirect(html);
      expect(r, isNotNull);
      expect(r!.message, contains('自动跳转'));
      expect(r.target, contains('forum.php'));
    });

    test('需要登录的跳转页标记 needsLogin', () {
      const html = '<html><body><div id="messagelink">'
          '<p>请先登录</p><a href="member.php?mod=logging&action=login">登录</a>'
          '</div></body></html>';
      final r = extractDiscuzRedirect(html);
      expect(r, isNotNull);
      expect(r!.needsLogin, isTrue);
    });
  });
}
