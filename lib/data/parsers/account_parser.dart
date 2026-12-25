import 'package:html/dom.dart' as dom;

import '../../core/config/app_config.dart';
import '../../core/utils/html_utils.dart';
import '../../core/utils/url_utils.dart';
import '../models/models.dart';

/// 账号相关解析：登录表单、登录结果、登录态、用户主页。
///
/// 52pojie 的登录验证码由 **JS 注入**（`updateseccode(...)` 模板里是
/// `<sec>` 占位符），所以首次打开登录页拿不到 `seccodeverify` 字段；
/// 只有服务端判定需要验证码时才会在表单里输出它。
/// 因此这里的流程是：
/// 1. `parseLoginForm` 读 action / formhash / referer，并检测是否已带验证码；
/// 2. 首次提交若返回「验证码填写错误」，`parseLoginResult` 会标出
///    `needSeccode`，界面再拉一次登录页 + 验证码图让用户填。
abstract final class AccountParser {
  /// 解析登录页表单。
  static LoginForm? parseLoginForm(String html) {
    final doc = HtmlUtils.parse(html);
    final form = doc.querySelector('form#loginform_Lp6s7, form[name="login"], form[id^="loginform_"]');
    if (form == null) return null;

    final action = form.attributes['action'];
    if (action == null || action.isEmpty) return null;

    final formhash = form.querySelector('input[name="formhash"]')?.attributes['value'] ?? '';
    final referer = form.querySelector('input[name="referer"]')?.attributes['value'];

    final seccodeInput = form.querySelector('input[name="seccodeverify"]');
    final hashInput = form.querySelector('input[name="seccodehash"]');
    // hash 必须从**登录表单内部**找：同一页还有找回密码表单，
    // 它也有一个 updateseccode，取错了图与校验就对不上。
    final idhash = _seccodeHashOf(form, doc);

    return LoginForm(
      action: UrlUtils.absolute(action) ?? action,
      formhash: formhash,
      needSeccode: seccodeInput != null || idhash != null,
      seccodeHash: hashInput?.attributes['value'] ?? idhash,
      referer: referer,
    );
  }

  /// 从 `updateseccode('cS', ...)` 或 `idhash=cS` 里取 hash。
  ///
  /// hash 长度不固定：实测登录表单是 2 位（`cS`），也有 4 位的情况。
  /// 之前写死 `{4}` 导致取不到，`needSeccode` 永远是 false，
  /// 提交时不带 `seccodeverify` —— 站点于是回「验证码填写错误」。
  static String? _seccodeHashOf(dom.Element form, dom.Document doc) {
    // 1. 表单内的 updateseccode 调用（最可靠）。
    final inForm = RegExp(r"updateseccode\('([A-Za-z0-9]{2,8})'").firstMatch(form.outerHtml);
    if (inForm != null) return inForm.group(1);

    // 2. 表单内隐藏字段 seccodehash 的兄弟输入框 idhash。
    final idhashInput = form.querySelector('input[name="idhash"]')?.attributes['value'];
    if (idhashInput != null && idhashInput.isNotEmpty) return idhashInput;

    // 3. 整页搜 idhash=xxxx（兜底）。
    final fromUrl = RegExp(r'idhash=([A-Za-z0-9]{2,8})').firstMatch(doc.outerHtml);
    return fromUrl?.group(1);
  }

  /// 验证码图片地址。`idhash` 必须与当前会话一致，否则返回空内容。
  static String seccodeImageUrl(String idhash) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return '${AppConfig.baseUrl}/misc.php?mod=seccode&update=$stamp&idhash=$idhash';
  }

  /// 解析登录提交结果。
  ///
  /// Discuz 登录成功会 302 到 referer；失败则渲染「提示信息」页，
  /// 正文在 `#messagetext` / `.alert_error` / `.alert_info` 里。
  static LoginResult parseLoginResult(String html, {required int statusCode, String? location}) {
    // 302 跳转 + 没有提示页 → 成功。
    if (statusCode >= 300 && statusCode < 400) {
      return const LoginResult(success: true);
    }

    final doc = HtmlUtils.parse(html);
    final messageEl = doc.querySelector('#messagetext, .alert_error, .alert_info, #returnmessage_Lp6s7');
    final message = HtmlUtils.normalize(messageEl?.text ?? '');

    if (message.isEmpty) {
      // 页面没有错误提示，且出现了退出链接 → 已登录。
      if (doc.querySelector('a[href*="action=logout"]') != null) {
        return const LoginResult(success: true);
      }
      return const LoginResult(success: false, message: '登录失败，请稍后重试');
    }

    final needSeccode = message.contains('验证码');
    final needQuestion = message.contains('安全问题') || message.contains('安全提问');
    return LoginResult(
      success: false,
      message: message,
      needSeccode: needSeccode,
      needSecurityQuestion: needQuestion,
    );
  }

  /// 从任意页面解析当前登录态。
  ///
  /// 已登录的 Discuz 页面头部有：
  /// `<div id="um"><strong class="vwmy"><a>用户名</a></strong>…<a href="member.php?mod=logging&action=logout">退出</a>`
  /// 游客则只有「登录/注册」。
  static SessionInfo parseSession(String html) {
    final doc = HtmlUtils.parse(html);
    final isLoggedIn = doc.querySelector('a[href*="action=logout"]') != null ||
        doc.querySelector('#um .vwmy') != null;

    if (!isLoggedIn) return SessionInfo.anonymous;

    final nameEl = doc.querySelector('#um .vwmy a') ?? doc.querySelector('.vwmy a') ?? doc.querySelector('#um strong a');
    final name = HtmlUtils.text(nameEl);
    final uid = UrlUtils.extractUid(nameEl?.attributes['href']);

    final avatar = UrlUtils.absolute(
      doc.querySelector('#um .avt img, #um img.avtm')?.attributes['src'],
    );

    final groupTitle = HtmlUtils.text(doc.querySelector('#um .xg1, #g_upmine'));

    return SessionInfo(
      uid: uid ?? 1,
      username: name.isEmpty ? null : name,
      avatar: avatar,
      groupTitle: groupTitle.isEmpty ? null : groupTitle,
      formhash: doc.querySelector('input[name="formhash"]')?.attributes['value'],
    );
  }

  /// 从页面里取 formhash（发帖/回复/签到都要）。
  static String? parseFormhash(String html) {
    final doc = HtmlUtils.parse(html);
    return doc.querySelector('input[name="formhash"]')?.attributes['value'];
  }

  /// 解析用户主页 `home.php?mod=space&uid=N`。
  ///
  /// 注意：游客访问他人空间常被 WAF 或权限拦截，字段缺失时返回 null 而不是瞎填。
  static UserProfile? parseUserProfile(String html, {required int uid}) {
    final doc = HtmlUtils.parse(html);
    final name = HtmlUtils.text(doc.querySelector('#uhd h2 .xs2, .h .xs2, h2.mbn a'));
    if (name.isEmpty && doc.querySelector('#uhd') == null) return null;

    final avatar = UrlUtils.absolute(
      doc.querySelector('#uhd .avtm img, .avtm img, #avatarfeed img')?.attributes['src'],
    );

    String? groupTitle;
    final groupEl = doc.querySelector('#uhd .xg1, .grouptitle');
    if (groupEl != null) {
      final t = HtmlUtils.text(groupEl);
      if (t.isNotEmpty) groupTitle = t;
    }

    int? posts;
    String? credits;
    String? registrationTime;
    String? lastActive;
    String? location;
    final extraCredits = <String, String>{};

    // 站点把积分体系换成「威望 / 吾爱币 / 贡献值 / 悬赏值 / 采纳率 / 热心值 / 违规」，
    // 资料页里是一行一个 `<li>吾爱币: 12</li>`（有的模板省略冒号）。
    final creditItem = RegExp(r'^([\u4e00-\u9fa5]{2,6})[:：]?\s*([\d.,]+\s*%?)$');
    final knownLabels = <String>{'帖子', '积分', '注册时间', '最后访问', '最后活动', '居住地', '来自'};

    for (final li in doc.querySelectorAll('#pbbs li, .pf_l li, ul.pf_l li')) {
      final text = HtmlUtils.text(li);
      if (text.startsWith('帖子')) {
        posts = HtmlUtils.parseCount(text.replaceFirst(RegExp(r'^帖子[:：]?\s*'), ''));
      } else if (text.startsWith('积分')) {
        credits = text.replaceFirst(RegExp(r'^积分[:：]?\s*'), '');
      } else if (text.startsWith('注册时间')) {
        registrationTime = text.replaceFirst(RegExp(r'^注册时间[:：]?\s*'), '');
      } else if (text.startsWith('最后访问') || text.startsWith('最后活动')) {
        lastActive = text.replaceFirst(RegExp(r'^最后(访问|活动)[:：]?\s*'), '');
      } else if (text.startsWith('居住地') || text.startsWith('来自')) {
        location = text.replaceFirst(RegExp(r'^(居住地|来自)[:：]?\s*'), '');
      } else {
        final m = creditItem.firstMatch(text);
        if (m != null && !knownLabels.contains(m.group(1))) {
          extraCredits[m.group(1)!] = m.group(2)!.replaceAll(' ', '');
        }
      }
    }

    // 兜底：有些页面把积分放在资料表格里，不是 #pbbs 列表。
    if (extraCredits.isEmpty) {
      final bodyText = HtmlUtils.normalize(doc.body?.text ?? '');
      final inline = RegExp(r'(吾爱币|贡献值|热心值|悬赏值|采纳率|违规|威望)[:：]?\s*([\d.,]+\s*%?)');
      for (final m in inline.allMatches(bodyText)) {
        extraCredits.putIfAbsent(m.group(1)!, () => m.group(2)!.replaceAll(' ', ''));
      }
    }

    return UserProfile(
      uid: uid,
      name: name.isEmpty ? '用户$uid' : name,
      avatar: avatar,
      groupTitle: groupTitle,
      posts: posts,
      credits: credits,
      registrationTime: registrationTime,
      lastActive: lastActive,
      location: location,
      extraCredits: extraCredits,
    );
  }

  /// 解析「提示信息」页，用于识别「需要登录 / 无权限」。
  static String? parseNotice(String html) {
    final doc = HtmlUtils.parse(html);
    final text = HtmlUtils.normalize(
      doc.querySelector('#messagetext, .alert_error, .alert_info')?.text ?? '',
    );
    return text.isEmpty ? null : text;
  }

  /// 解析每日签到（Discuz 任务 `id=2`）的提示页。
  ///
  /// 站点没有签到 JSON 接口：申请任务 → 领取奖励后返回一张「提示信息」页，
  /// 只能按 `#messagetext` 里的文案判定结果（原站脚本同样这么做）：
  /// - 「恭喜」 → 本次签到成功；
  /// - 「不是进行中的任务」 → 今日已签到；
  /// - 「您需要先登录」 → 登录态失效。
  static SignResult parseSignResult(String html) {
    final doc = HtmlUtils.parse(html);
    final notice = HtmlUtils.normalize(
      doc.querySelector('#messagetext p')?.text ??
          doc.querySelector('#messagetext')?.text ??
          '',
    );
    if (notice.isEmpty) {
      return const SignResult(outcome: SignOutcome.failed, message: '签到失败：站点未返回提示');
    }
    if (notice.contains('您需要先登录')) {
      return SignResult(outcome: SignOutcome.notLoggedIn, message: notice);
    }
    if (notice.contains('恭喜')) {
      return SignResult(outcome: SignOutcome.success, message: notice);
    }
    if (notice.contains('不是进行中的任务') || notice.contains('已完成')) {
      return SignResult(outcome: SignOutcome.alreadySigned, message: notice);
    }
    return SignResult(outcome: SignOutcome.failed, message: notice);
  }
}

/// 登录结果。
class LoginResult {
  const LoginResult({
    required this.success,
    this.message,
    this.needSeccode = false,
    this.needSecurityQuestion = false,
  });

  final bool success;
  final String? message;
  final bool needSeccode;
  final bool needSecurityQuestion;
}

