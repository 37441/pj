import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/logging/app_logger.dart';
import '../core/logging/error_reporter.dart';
import '../core/network/cookie_manager.dart';
import '../core/network/forum_http_client.dart';
import '../data/api/forum_api.dart';
import '../data/models/models.dart';
import '../data/parsers/account_parser.dart' show LoginResult;
import 'settings_service.dart';

/// 全局应用状态：持有 API、登录态、设置。
///
/// 用 [InheritedNotifier] 暴露，避免引入第三方状态管理依赖 —— 这个项目
/// 的状态很浅（会话 + 设置），ChangeNotifier 足够。
class AppState extends ChangeNotifier {
  AppState({required this.api, required this.cookies, required this.settings});

  final ForumApi api;
  final CookieManager cookies;
  final SettingsService settings;

  SessionInfo _session = SessionInfo.anonymous;
  SessionInfo get session => _session;

  bool _sessionLoaded = false;
  bool get sessionLoaded => _sessionLoaded;

  bool get isLoggedIn => _session.isLoggedIn;

  /// 初始化：装 cookie 拦截器并恢复登录态。
  static Future<AppState> bootstrap() async {
    final settings = await SettingsService.create();

    // 日志尽早就位：后面的任何一步失败都应有记录。
    await _initLogging(settings);
    AppLog.i('app', '启动，日志级别=${settings.verboseLog ? '详细' : '常规'}');

    final cookies = await CookieManager.create();

    final dio = Dio(ForumHttpClient.baseOptions());
    cookies.attach(dio);
    final client = ForumHttpClient(dio: dio);
    final api = ForumApi(client: client, cookies: cookies);

    final state = AppState(api: api, cookies: cookies, settings: settings);
    await state.refreshSession();
    return state;
  }

  /// 日志落盘目录 + 全局异常接管。
  ///
  /// 失败（比如取不到目录）不能让应用起不来，所以整段都包在 try 里。
  static Future<void> _initLogging(SettingsService settings) async {
    try {
      final support = await getApplicationSupportDirectory();
      AppLog.configure(
        directory: '${support.path}/logs',
        minLevel: settings.verboseLog ? LogLevel.debug : LogLevel.info,
        mirror: kDebugMode ? debugPrint : null,
      );
      ErrorReporter.install();
    } catch (error) {
      AppLog.w('app', '日志初始化失败，仅内存记录', details: '$error');
    }
  }

  /// 刷新登录态。网络失败时保持「未登录」而不抛异常，避免启动即崩。
  Future<void> refreshSession() async {
    try {
      _session = await api.fetchSession();
      if (_session.isLoggedIn) {
        AppLog.i('auth', '已登录：${_session.username ?? 'uid=${_session.uid}'}');
      } else {
        AppLog.i('auth', '当前为游客状态');
      }
    } catch (error, stack) {
      // 不抛异常，但必须留下痕迹：否则「为什么总是未登录」无从查起。
      AppLog.w(
        'auth',
        '登录态刷新失败，按未登录处理',
        details: '$error',
      );
      AppLog.e('auth', '刷新登录态异常', error: error, stack: stack);
      _session = SessionInfo.anonymous;
    }
    _sessionLoaded = true;
    notifyListeners();
    if (_session.isLoggedIn) unawaited(loadMyProfile());
  }

  Future<void> login({
    required String username,
    required String password,
    String? seccode,
  }) async {
    AppLog.i('auth', '开始登录：$username');
    final form = await api.fetchLoginForm();
    AppLog.d('auth', '登录表单就绪', details: 'needSeccode=${form.needSeccode}');
    final result = await api.login(
      form: form,
      username: username,
      password: password,
      seccode: seccode,
    );
    if (!result.success) {
      AppLog.w(
        'auth',
        '登录失败',
        details: '${result.message ?? '未知原因'}'
            '${result.needSeccode ? ' · 需要验证码' : ''}',
      );
      throw LoginFailure(result);
    }
    AppLog.i('auth', '登录成功');
    await refreshSession();
  }

  /// 把网页登录拿到的 Cookie 头写进本地 jar。
  ///
  /// 这是网页登录接管 Dio 请求的唯一入口：原生 WebView 在真实页面里
  /// 完成了人机验证并拿到 `_auth`，剩下的就只是把凭据搬过来。
  Future<void> importCookies(String header) async {
    await cookies.saveHeader(header);
    AppLog.i('auth', '已导入网页登录 Cookie');
  }

  Future<void> logout() async {
    AppLog.i('auth', '退出登录');
    await api.logout();
    _session = SessionInfo.anonymous;
    _myProfile = null;
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // 账号信息（吾爱币 / 贡献值 等）
  // -------------------------------------------------------------------------

  UserProfile? _myProfile;
  UserProfile? get myProfile => _myProfile;

  bool _profileLoading = false;
  bool get profileLoading => _profileLoading;

  /// 拉取当前账号的资料页，拿积分体系（吾爱币、贡献值、热心值…）。
  ///
  /// 游客拿不到资料页，未登录直接返回；失败只记日志，不打断 UI。
  Future<void> loadMyProfile({bool force = false}) async {
    if (!isLoggedIn || _profileLoading) return;
    if (!force && _myProfile?.uid == _session.uid) return;
    _profileLoading = true;
    notifyListeners();
    try {
      _myProfile = await api.fetchUserProfile(_session.uid);
      AppLog.d('profile', '账号资料已更新', details: '吾爱币等 ${_myProfile?.extraCredits.length ?? 0} 项');
    } catch (error, stack) {
      AppLog.w('profile', '读取账号资料失败', details: '$error');
      AppLog.e('profile', '账号资料异常', error: error, stack: stack);
    } finally {
      _profileLoading = false;
      notifyListeners();
    }
  }

  /// 需要验证码时，登录页据此决定是否显示输入框。
  Future<LoginForm> loginForm() => api.fetchLoginForm();

  // -------------------------------------------------------------------------
  // 每日签到
  // -------------------------------------------------------------------------

  SignResult? _signResult;
  SignResult? get signResult => _signResult;

  bool _signing = false;
  bool get signing => _signing;

  /// 今天的本地日期键（`yyyy-MM-dd`）。
  static String todayKey() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  /// 今天是否已签到：本地记录或本次会话的结果都算。
  bool get signedToday {
    if (settings.lastSignDate == todayKey()) return true;
    return _signResult?.ok ?? false;
  }

  /// 手动签到。并发调用会复用进行中的请求。
  Future<SignResult> signDaily() async {
    if (_signing) {
      return _signResult ??
          const SignResult(outcome: SignOutcome.failed, message: '签到进行中');
    }
    _signing = true;
    notifyListeners();
    try {
      final result = await api.signDaily();
      _signResult = result;
      if (result.ok) await settings.setLastSignDate(todayKey());
      if (result.outcome == SignOutcome.notLoggedIn) {
        // 站点说没登录 —— 本地登录态已失效，别让 UI 继续显示已登录。
        _session = SessionInfo.anonymous;
      }
      return result;
    } catch (error, stack) {
      AppLog.w('sign', '签到请求失败', details: '$error');
      AppLog.e('sign', '签到异常', error: error, stack: stack);
      const result = SignResult(outcome: SignOutcome.failed, message: '签到失败，请检查网络后重试');
      _signResult = result;
      return result;
    } finally {
      _signing = false;
      notifyListeners();
    }
  }

  /// 每日首开自动签到：已登录 + 设置开启 + 今天还没签过。
  Future<void> maybeAutoSign() async {
    if (!isLoggedIn || !settings.autoSign || _signing || signedToday) return;
    AppLog.i('sign', '触发每日自动签到');
    await signDaily();
  }
}

/// 登录失败：把解析出的原因原样带给 UI（含"需要验证码"标记）。
class LoginFailure implements Exception {
  const LoginFailure(this.result);

  final LoginResult result;

  String get message => result.message ?? '登录失败';

  bool get needSeccode => result.needSeccode;

  @override
  String toString() => message;
}
