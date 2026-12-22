import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../data/parsers/account_parser.dart';
import '../services/app_state.dart';
import '../widgets/site_image.dart';
import '../widgets/state_view.dart';

/// 登录页。
///
/// 52pojie 的登录流程有两个坑，这里都按真实行为处理：
/// 1. `formhash` + `loginhash` 必须取自打开登录页时的那次响应，不能自己拼；
/// 2. 验证码输入框是 JS 注入的，HTML 里没有 `seccodeverify` 字段，
///    所以第一次提交常常回「验证码填写错误」—— 拿到这个提示后必须
///    自动切到「显示验证码」状态，让用户补填再提交。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  LoginForm? _form;
  Object? _formError;
  bool _loadingForm = true;

  bool _submitting = false;
  String? _message;
  bool _showCode = false;

  /// 每次刷新验证码加一个时间戳，避免图片缓存住旧图。
  int _codeStamp = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadForm());
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadForm({bool keepCode = false}) async {
    setState(() {
      _loadingForm = true;
      _formError = null;
    });
    try {
      final form = await AppScope.read(context).loginForm();
      if (!mounted) return;
      setState(() {
        _form = form;
        _loadingForm = false;
        if (!keepCode) _showCode = form.needSeccode;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _formError = error;
        _loadingForm = false;
      });
    }
  }

  Future<void> _submit() async {
    final form = _form;
    if (form == null || _submitting) return;
    final username = _userCtrl.text.trim();
    final password = _passCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _message = '请填写用户名和密码');
      return;
    }
    if (_showCode && _codeCtrl.text.trim().isEmpty) {
      setState(() => _message = '请填写验证码');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _message = null;
    });

    final state = AppScope.read(context);
    try {
      await state.login(
        username: username,
        password: password,
        seccode: _showCode ? _codeCtrl.text.trim() : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on LoginFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _message = failure.message;
        // 站点说要验证码（或验证码填错），就把它亮出来，并换一张图。
        if (failure.needSeccode || _looksLikeCaptchaError(failure.message)) {
          _showCode = true;
          _codeCtrl.clear();
          _codeStamp = DateTime.now().millisecondsSinceEpoch;
        }
      });
      // 表单 hash 用过一次就可能失效，重新取一份。
      await _loadForm(keepCode: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _message = describeError(error);
      });
    }
  }

  static bool _looksLikeCaptchaError(String text) =>
      text.contains('验证码') || text.contains('secchode') || text.contains('seccode');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('登录吾爱破解')),
      body: StateView(
        loading: _loadingForm,
        error: _formError,
        onRetry: _loadForm,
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
            TextField(
              controller: _userCtrl,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(
                labelText: '用户名 / 邮箱',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passCtrl,
              obscureText: true,
              textInputAction: _showCode ? TextInputAction.next : TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _showCode ? null : _submit(),
              decoration: const InputDecoration(
                labelText: '密码',
                prefixIcon: Icon(Icons.key_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            if (_showCode && _form?.seccodeHash != null) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeCtrl,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: '验证码',
                        prefixIcon: Icon(Icons.verified_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => setState(() {
                      _codeStamp = DateTime.now().millisecondsSinceEpoch;
                    }),
                    child: SiteImage(
                      // _codeStamp 变了 key 就变，组件整体重建，拿到新图。
                      key: ValueKey(_codeStamp),
                      // update 参数变了 URL 就变，forceRefresh 让缓存失效。
                      AccountParser.seccodeImageUrl(_form!.seccodeHash!),
                      width: 108,
                      height: 52,
                      fit: BoxFit.fill,
                      placeholderIcon: Icons.refresh,
                      // 验证码图必须当成从登录页发出的请求，否则站点不认。
                      referer: '${AppConfig.baseUrl}/member.php?mod=logging&action=login',
                      forceRefresh: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '看不清？点图片换一张',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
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
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('登录'),
            ),
            const SizedBox(height: 18),
            Text(
              '本应用直接复用站点网页登录流程，不保存你的密码；'
              '登录凭据只以 Cookie 形式存在本机。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
            ),
          ],
        ),
      ),
    );
  }
}
