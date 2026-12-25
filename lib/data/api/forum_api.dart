import '../../core/config/app_config.dart';
import '../../core/logging/app_logger.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/cookie_manager.dart';
import '../../core/network/forum_http_client.dart';
import '../../core/utils/gbk_text.dart';
import '../../core/utils/url_utils.dart';
import '../../services/web_login_bridge.dart';
import '../models/models.dart';
import '../parsers/account_parser.dart';
import '../parsers/forum_index_parser.dart';
import '../parsers/portal_parser.dart';
import '../parsers/ranklist_parser.dart';
import '../parsers/thread_detail_parser.dart';
import '../parsers/thread_list_parser.dart';

/// 论坛业务接口。
///
/// 每个方法 = 一次页面抓取 + 一次解析。没有 JSON API，全部靠 HTML。
/// 错误一律抛 [ApiException]，由 UI 层统一展示。
class ForumApi {
  ForumApi({required ForumHttpClient client, required CookieManager cookies})
      : _client = client,
        _cookies = cookies;

  final ForumHttpClient _client;
  final CookieManager _cookies;

  /// 解析结果为空时的统一处理：带上页面片段落日志，再抛解析异常。
  ///
  /// 这类问题在用户侧只表现为「空白页」，没有页面片段就完全无法判断
  /// 是站点改版、WAF 拦截还是登录态失效。
  Never _parseFailed(String what, String url, String html) {
    AppLog.e(
      'parse',
      '$what 解析为空',
      details: '$url · ${AppLogger.snippet(html)}',
    );
    throw ApiException('$what解析为空，站点结构可能已变更', kind: ApiErrorKind.parse);
  }

  // -------------------------------------------------------------------------
  // 首页 / 版块
  // -------------------------------------------------------------------------

  /// 首页版块索引（`forum.php`）。
  Future<List<ForumGroup>> fetchForumIndex() async {
    final response = await _client.get('/forum.php');
    final groups = ForumIndexParser.parse(response.text);
    if (groups.isEmpty) {
      _parseFailed('首页版块列表', response.finalUrl ?? '/forum.php', response.text);
    }
    return groups;
  }

  /// 门户首页（`portal.php`）。
  Future<List<PortalBlock>> fetchPortal() async {
    final response = await _client.get('/portal.php');
    return PortalParser.parse(response.text);
  }

  /// 版块主题列表。
  Future<ThreadListResult> fetchThreads({
    required int fid,
    int page = 1,
  }) async {
    final response = await _client.get(
      '/forum.php',
      query: {'mod': 'forumdisplay', 'fid': '$fid', 'page': '$page'},
      referer: '${AppConfig.baseUrl}/forum-$fid-1.html',
    );
    final result = ThreadListParser.parse(response.text);
    if (result.threads.isEmpty && result.page.total <= 1) {
      // 版块可能是空版或需要权限，返回空列表而不是抛错。
      return result;
    }
    return result;
  }

  /// 导读：最新发表 / 最新回复 / 热门。
  ///
  /// 注意：`mod=guide` 不支持按版块过滤（实测带 `fid=` 仍返回全站帖子），
  /// 所以首页的板块筛选走 [fetchBoardThreads]。
  Future<ThreadListResult> fetchGuide({GuideView view = GuideView.newThread, int page = 1}) async {
    final response = await _client.get(
      '/forum.php',
      query: {
        'mod': 'guide',
        'view': view.queryValue,
        if (page > 1) 'page': '$page',
      },
    );
    return ThreadListParser.parse(response.text);
  }

  /// 版块列表（首页板块筛选用）：按 `forumdisplay` 抓该版块的帖子。
  ///
  /// [view] 映射成版块列表的排序 / 筛选参数：
  /// - 最新 → `orderby=dateline`
  /// - 回复 → `orderby=replies`
  /// - 热门 → `orderby=heats`
  /// - 精华 → `filter=digest`
  Future<ThreadListResult> fetchBoardThreads({
    required int fid,
    GuideView view = GuideView.newThread,
    int page = 1,
  }) async {
    final response = await _client.get(
      '/forum.php',
      query: {
        'mod': 'forumdisplay',
        'fid': '$fid',
        ...view.boardQuery,
        if (page > 1) 'page': '$page',
      },
      referer: '${AppConfig.baseUrl}/forum-$fid-1.html',
    );
    final result = ThreadListParser.parse(response.text);
    if (view == GuideView.digest) {
      // 精华筛选页不渲染精华图标，解析器识别不到 isDigest，这里直接补标。
      return ThreadListResult(
        threads: [
          for (final thread in result.threads)
            thread.isDigest ? thread : thread.copyWith(isDigest: true),
        ],
        page: result.page,
        forumName: result.forumName,
      );
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // 帖子
  // -------------------------------------------------------------------------

  /// 帖子详情。
  Future<ThreadDetail> fetchThread({required int tid, int page = 1}) async {
    final response = await _client.get(
      UrlUtils.threadUrl(tid, page: page),
      referer: AppConfig.baseUrl,
    );
    final detail = ThreadDetailParser.parse(response.text, fallbackTid: tid);
    if (detail.posts.isEmpty) {
      _parseFailed('帖子 $tid 内容', response.finalUrl ?? '', response.text);
    }
    return detail;
  }

  // -------------------------------------------------------------------------
  // 排行榜
  // -------------------------------------------------------------------------

  /// 排行榜。[query] 是 `misc.php?mod=ranklist` 后面的参数串，
  /// 例如 `type=thread&view=replies&orderby=thisweek`。
  Future<RankResult> fetchRanklist({String query = 'type=thread&view=replies&orderby=thisweek'}) async {
    final response = await _client.get('/misc.php?mod=ranklist&$query');
    final result = RanklistParser.parse(response.text);
    if (result.entries.isEmpty) {
      _parseFailed('排行榜', response.finalUrl ?? '', response.text);
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // 账号
  // -------------------------------------------------------------------------

  /// 读取当前登录态（抓一次首页即可，游客也能抓）。
  Future<SessionInfo> fetchSession() async {
    final response = await _client.get('/forum.php');
    final session = AccountParser.parseSession(response.text);
    if (!session.isLoggedIn) {
      // cookie 里可能有 auth 但已过期，这里以页面为准。
      return SessionInfo.anonymous;
    }
    return session;
  }

  /// 打开登录页，拿 action / formhash / 是否需要验证码。
  Future<LoginForm> fetchLoginForm() async {
    final response = await _client.get(
      '/member.php',
      query: {'mod': 'logging', 'action': 'login'},
      referer: AppConfig.baseUrl,
    );
    final form = AccountParser.parseLoginForm(response.text);
    if (form == null) {
      _parseFailed('登录页表单', response.finalUrl ?? '', response.text);
    }
    return form;
  }

  /// 提交登录。
  Future<LoginResult> login({
    required LoginForm form,
    required String username,
    required String password,
    String? seccode,
    String? questionId,
    String? answer,
  }) async {
    final fields = <String, String>{
      'formhash': form.formhash,
      'referer': form.referer ?? AppConfig.baseUrl,
      'username': username,
      'password': password,
      'questionid': questionId ?? '0',
      'answer': answer ?? '',
      'cookietime': '7776000',
      'loginsubmit': 'true',
    };
    if (seccode != null && seccode.isNotEmpty && form.seccodeHash != null) {
      fields['seccodehash'] = form.seccodeHash!;
      fields['seccodeverify'] = seccode;
      fields['seccodemodid'] = 'member::logging';
    }

    final response = await _client.postForm(
      form.action,
      fields: fields,
      referer: AppConfig.baseUrl,
      // 不跟随重定向：登录成功时 Location 是成功标志，跟丢就判不出来。
      // 失败时站点直接 200 返回提示页（验证码错、密码错）。
      noFollowRedirect: true,
      // 提示页要交给 parseLoginResult 解析，不能当异常抛掉。
      allowNoticePage: true,
    );

    final result = AccountParser.parseLoginResult(
      response.text,
      statusCode: response.statusCode,
      location: response.headers['location'],
    );

    // 302 之外的情况：再抓一次首页确认。
    if (result.success) {
      final session = await fetchSession();
      if (!session.isLoggedIn) {
        return const LoginResult(success: false, message: '登录未生效，请检查账号密码');
      }
    }
    return result;
  }

  /// 退出登录。
  Future<void> logout() async {
    try {
      final session = await fetchSession();
      final formhash = session.formhash;
      if (formhash != null && formhash.isNotEmpty) {
        await _client.get(
          '/member.php',
          query: {'mod': 'logging', 'action': 'logout', 'formhash': formhash},
        );
      }
    } on ApiException {
      // 站点异常也要清本地 cookie。
    } finally {
      await _cookies.clear();
    }
  }

  /// 每日签到。
  ///
  /// 52pojie 的签到是 Discuz 任务 `id=2`：先申请任务（`do=apply`），
  /// 再领取奖励（`do=draw`），结果在 draw 返回的提示页里。
  ///
  /// 站点 WAF 对签到这类接口要求过 JS 挑战：纯 Dio 请求只会拿到 403 挑战页，
  /// 而且 apply 页还会弹 4 位数字验证码。所以签到一律走系统 WebView
  /// （[WebSignActivity]）：它跑过 WAF 挑战、把验证码图抠出来弹窗让用户填，
  /// 用户点「确定」后直接把输入值写回页面表单提交，再把结果提示页 HTML
  /// 交给 [AccountParser.parseSignResult] 判定。
  Future<SignResult> signDaily() async {
    AppLog.i('sign', '开始签到（任务 id=2，弹窗验证码）');
    return _signViaWeb();
  }

  /// WebView 签到：把 cookie jar 的登录态注入系统 WebView，
  /// 由真实浏览器跑过 WAF 挑战、弹窗收集验证码，依次完成 apply / draw，
  /// 返回最终提示页 HTML。
  Future<SignResult> _signViaWeb() async {
    final cookies = await _cookies.exportForWeb();
    final web = await WebLoginBridge.signViaWeb(cookies);
    if (!web.ok) {
      final reason = web.error ?? '站点安全校验未通过，请稍后重试';
      AppLog.w('sign', 'WebView 签到未拿到页面', details: reason);
      return SignResult(outcome: SignOutcome.failed, message: '签到失败：$reason');
    }
    final result = AccountParser.parseSignResult(web.html!);
    AppLog.i('sign', 'WebView 签到结果：${result.outcome} · ${result.message}');
    return result;
  }

  /// 用户主页（「我的」页账号资料：吾爱币 / 贡献值 / 热心值等）。
  ///
  /// 这个接口很容易被站点 WAF 403 挑战页拦下（Dio 拿到的页面里没有资料字段），
  /// 所以 Dio 抛 wafBlocked 或者解析不出资料时，改用透明 WebView 抓同一页
  /// （见 [WebLoginBridge.fetchViaWeb]），跑过挑战 JS 后再解析。
  Future<UserProfile> fetchUserProfile(int uid) async {
    final url = Uri.parse('${AppConfig.baseUrl}/home.php')
        .replace(queryParameters: {'mod': 'space', 'uid': '$uid'})
        .toString();
    try {
      final response = await _client.get(
        '/home.php',
        query: {'mod': 'space', 'uid': '$uid'},
        referer: AppConfig.baseUrl,
      );
      final profile = AccountParser.parseUserProfile(response.text, uid: uid);
      if (profile != null) return profile;
      AppLog.w('profile', 'Dio 返回页面解析不到资料，改用 WebView 抓取', details: url);
    } on ApiException catch (error) {
      if (!error.isWaf) rethrow;
      AppLog.w('profile', 'Dio 被站点安全校验拦截（WAF 403），改用 WebView 抓取', details: '$error');
    }

    final cookies = await _cookies.exportForWeb();
    final web = await WebLoginBridge.fetchViaWeb(url, cookies);
    if (web.ok) {
      final profile = AccountParser.parseUserProfile(web.html!, uid: uid);
      if (profile != null) return profile;
      AppLog.w('profile', 'WebView 抓到的页面仍未解析出资料');
    } else {
      AppLog.w('profile', 'WebView 抓取账号资料失败', details: web.error ?? '未知原因');
    }
    throw const ApiException('无法读取用户资料（可能被站点限制）', kind: ApiErrorKind.forumMessage);
  }

  // -------------------------------------------------------------------------
  // 搜索
  // -------------------------------------------------------------------------

  /// 搜索主题。
  ///
  /// 52pojie 的搜索对游客不开放：游客请求 `search.php` 会被 302 到 bing，
  /// 登录用户才有结果页。所以这里明确抛 unauthorized，让 UI 提示去登录。
  Future<ThreadListResult> search({required String keyword, int page = 1}) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return const ThreadListResult(threads: [], page: PageInfo());
    }
    final clipped = trimmed.length > AppConfig.maxSearchLength
        ? trimmed.substring(0, AppConfig.maxSearchLength)
        : trimmed;

    final session = await fetchSession();
    if (!session.isLoggedIn) {
      throw const ApiException(
        '吾爱破解的搜索仅对登录用户开放',
        kind: ApiErrorKind.unauthorized,
        forumMessage: '请先登录后再搜索',
      );
    }

    // 搜索必须先 POST 一次建立搜索状态，Discuz 才会返回结果页。
    final formResponse = await _client.get('/search.php', query: {'mod': 'forum'});
    final formhash = AccountParser.parseFormhash(formResponse.text) ?? session.formhash ?? '';

    final response = await _client.postForm(
      '/search.php?searchsubmit=yes',
      fields: {
        'mod': 'forum',
        'srchtxt': clipped,
        'formhash': formhash,
        'searchsubmit': 'yes',
      },
      referer: '${AppConfig.baseUrl}/search.php?mod=forum',
    );

    if (response.statusCode >= 300 && response.statusCode < 400) {
      throw const ApiException('搜索被重定向，可能需要重新登录', kind: ApiErrorKind.unauthorized);
    }

    final result = ThreadListParser.parse(response.text);
    return ThreadListResult(threads: result.threads, page: PageInfo(current: page, total: 1));
  }

  /// 下载附件/图片的原始字节（带登录 cookie 与 Referer）。
  Future<ForumResponse> download(String url) {
    return _client.get(url, isAttachment: true);
  }

  /// 站内相对链接 → 绝对链接，供 UI 使用。
  String absoluteUrl(String url) => UrlUtils.absolute(url, base: AppConfig.baseUrl) ?? url;

  /// 用于构造 GBK 查询串（搜索、跳转）。
  String gbkQuery(String text) => GbkText.encodeQueryComponent(text);
}

/// 首页板块筛选项。fid 对应站点版块地址 `forum-<fid>-1.html`。
enum HomeBoard {
  reward(8, '悬赏问答区'),
  software(16, '精品软件区');

  const HomeBoard(this.fid, this.label);

  final int fid;
  final String label;
}

/// 导读视图。
enum GuideView {
  newThread('newthread', '最新发表'),
  newReply('new', '最新回复'),
  hot('hot', '最新热门'),
  digest('digest', '最新精华');

  const GuideView(this.queryValue, this.label);

  final String queryValue;
  final String label;

  /// 映射成 `mod=forumdisplay` 的排序 / 筛选参数。
  ///
  /// 实测（2026-12）：`orderby=dateline|replies|heats` 与 `filter=digest`
  /// 对 fid=8 / fid=16 都生效；`filter=digest&digest=1` 反而返回空页。
  Map<String, String> get boardQuery => switch (this) {
    GuideView.newThread => const {'orderby': 'dateline'},
    GuideView.newReply => const {'orderby': 'replies'},
    GuideView.hot => const {'orderby': 'heats'},
    GuideView.digest => const {'filter': 'digest'},
  };
}
