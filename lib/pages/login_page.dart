import 'dart:io';

import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../services/web_login_bridge.dart';
import '../widgets/state_view.dart';

/// 登录页。
///
/// 为什么不做内嵌表单：52pojie 把 Discuz 原生验证码换成了自建的
/// `cdc_recaptcha` 插件（按 Google reCAPTCHA → hCaptcha → Turnstile 探测），
/// 必须在真实浏览器环境里完成一次人机验证才发 token。纯 HTTP 提交
/// 永远回「验证码填写错误」。
///
/// 所以这里只做一件事：拉起系统 WebView 打开站点真实登录页，
/// 用户在网页里完成登录（含人机验证），成功判定交给原生侧看 `_auth`
/// cookie，拿到后回传给应用自己的持久化 cookie jar。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _opening = false;
  String? _message;

  Future<void> _openWebLogin() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _message = null;
    });

    final state = AppScope.read(context);
    try {
      final header = await WebLoginBridge.openLoginPage();
      if (!mounted) return;

      if (header == null || header.isEmpty) {
        setState(() {
          _opening = false;
          _message = '未完成登录（已取消）';
        });
        return;
      }

      // 把 WebView 的 cookie 搬进应用自己的 jar，再回站点确认登录态。
      final cookies = WebLoginBridge.parseCookieHeader(header);
      if (cookies.isEmpty) {
        setState(() {
          _opening = false;
          _message = '登录窗口未返回有效凭据，请重试';
        });
        return;
      }
      await state.importCookies(header);
      await state.refreshSession();

      if (!mounted) return;
      if (state.isLoggedIn) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _opening = false;
          _message = '已拿到凭据但站点未确认登录，请重试';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _message = describeError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('登录吾爱破解')),
      body: StateView(
        loading: false,
        error: null,
        onRetry: _openWebLogin,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Center(
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.brand,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.lock_open_rounded, color: Colors.white, size: 32),
                  ),
                  const SizedBox(height: 12),
                  Text(AppConfig.siteName, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '登录后可搜索、下载附件、查看完整内容',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.brand.withAlpha(12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.brand.withAlpha(60)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shield_outlined, size: 18, color: AppColors.brand),
                      const SizedBox(width: 8),
                      Text('在网页里登录，更安全', style: theme.textTheme.titleSmall),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '吾爱破解的登录页有真人验证，只能在网页里完成。\n'
                    '点击下方按钮打开站点官方登录页，登录成功后会自动返回本应用。',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor, height: 1.6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            if (_message != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.danger.withAlpha(70)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline, size: 18, color: AppColors.danger),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _message!,
                        style: theme.textTheme.bodySmall?.copyWith(color: AppColors.danger),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            FilledButton(
              onPressed: _opening ? null : _openWebLogin,
              child: _opening
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('打开网页登录'),
            ),
            const SizedBox(height: 18),
            Text(
              '本应用不保存你的密码；登录凭据只以 Cookie 形式存在本机。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
            ),
            if (Platform.isAndroid) ...[
              const SizedBox(height: 8),
              Text(
                '登录页在系统浏览器组件中打开，需联网加载人机验证服务。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
