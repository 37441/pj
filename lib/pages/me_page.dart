import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../services/app_state.dart';
import '../widgets/site_image.dart';
import '../widgets/state_view.dart';
import 'search_page.dart';

/// 我的：登录态卡片 + 功能入口。
class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  @override
  void initState() {
    super.initState();
    // 进入我的页时补拉一次账号资料（吾爱币、贡献值等）。
    // 登录流程里的首次拉取可能正好撞上 WAF 403，这里兜底重试。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = AppScope.of(context);
      if (state.isLoggedIn) unawaited(state.loadMyProfile());
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final loggedIn = state.isLoggedIn;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: RefreshIndicator(
        onRefresh: () async {
          final state = AppScope.of(context);
          await state.refreshSession();
          if (state.isLoggedIn) await state.loadMyProfile(force: true);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
          children: [
            _ProfileCard(state: state),
            const SizedBox(height: 14),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: AppTheme.cardDecoration(context),
              child: Column(
                children: [
                  _EntryTile(
                    icon: Icons.leaderboard_outlined,
                    title: '排行榜',
                    subtitle: '主题榜 / 用户榜',
                    onTap: () => Navigator.of(context).push(AppRoutes.ranklist()),
                  ),
                  const Divider(height: 1, indent: 56),
                  _EntryTile(
                    icon: Icons.search_outlined,
                    title: '站内搜索',
                    subtitle: loggedIn ? '搜索帖子' : '需要登录后使用',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const SearchPage()),
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  _EntryTile(
                    icon: Icons.settings_outlined,
                    title: '设置',
                    subtitle: '主题、字号、关于',
                    onTap: () => Navigator.of(context).push(AppRoutes.settings()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '${AppConfig.siteName}非官方客户端 · 内容来自论坛网页',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
            ),
            if (!state.sessionLoaded) ...[
              const SizedBox(height: 12),
              const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = state.session;

    if (!state.sessionLoaded) {
      return Container(
        height: 108,
        decoration: AppTheme.cardDecoration(context),
        alignment: Alignment.center,
        child: const CircularProgressIndicator(strokeWidth: 2.4),
      );
    }

    if (!state.isLoggedIn) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: AppTheme.cardDecoration(context),
        child: Row(
          children: [
            const UserAvatar(url: null, size: 54),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('尚未登录', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    '登录后可搜索、下载附件',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(AppRoutes.login());
                await state.refreshSession();
              },
              child: const Text('登录'),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: session.uid > 0
                    ? () => Navigator.of(context).push(
                          AppRoutes.user(session.uid, name: session.username),
                        )
                    : null,
                child: UserAvatar(url: session.avatar, size: 56),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.username ?? '已登录用户',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (session.groupTitle != null && session.groupTitle!.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.brand.withAlpha(24),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              session.groupTitle!,
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: AppColors.brand),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          'UID ${session.uid}',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_hasCredits(state) || state.profileLoading || state.profileFailed) ...[
            const SizedBox(height: 14),
            _CreditBar(state: state),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _SignButton(state: state)),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('退出登录'),
                        content: const Text('退出后需重新登录才能使用搜索和附件下载。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogContext).pop(false),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(dialogContext).pop(true),
                            child: const Text('退出'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      try {
                        await state.logout();
                      } catch (_) {
                        // 退出失败也只清本地状态，避免卡在登录态。
                      }
                    }
                  },
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('退出登录'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 是否已有可展示的积分项（吾爱币、贡献值等）。
bool _hasCredits(AppState state) {
  final profile = state.myProfile;
  return profile != null &&
      (profile.extraCredits.isNotEmpty || (profile.credits ?? '').isNotEmpty);
}

/// 账号积分栏：登录后展示「吾爱币 / 贡献值 / 热心值」等。
class _CreditBar extends StatelessWidget {
  const _CreditBar({required this.state});

  final AppState state;

  static const _preferredOrder = <String>[
    '吾爱币',
    '威望',
    '贡献值',
    '热心值',
    '悬赏值',
    '采纳率',
    '违规',
    '积分',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = state.myProfile;
    final items = <MapEntry<String, String>>[];
    if (profile != null) {
      if (profile.extraCredits.isNotEmpty) {
        final keys = profile.extraCredits.keys.toList()
          ..sort((a, b) {
            final ia = _preferredOrder.indexOf(a);
            final ib = _preferredOrder.indexOf(b);
            return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
          });
        for (final k in keys) {
          items.add(MapEntry(k, profile.extraCredits[k] ?? '—'));
        }
      } else if ((profile.credits ?? '').isNotEmpty) {
        items.add(MapEntry('积分', profile.credits!));
      }
    }

    if (items.isEmpty) {
      if (state.profileFailed) {
        return Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: theme.hintColor),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '账号积分读取失败，点击重试',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
              ),
            ),
            TextButton(
              onPressed: state.profileLoading ? null : () => state.loadMyProfile(force: true),
              child: const Text('重试'),
            ),
          ],
        );
      }
      return Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(
            '正在读取账号积分…',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.brand.withAlpha(14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final item in items)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.brand,
                  ),
                ),
                Text(
                  item.key,
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// 每日签到按钮：未签显示「每日签到」，签到后变为「今日已签到」。
class _SignButton extends StatelessWidget {
  const _SignButton({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final signed = state.signedToday;
    final signing = state.signing;
    return FilledButton.icon(
      onPressed: signing ? null : () => _sign(context),
      icon: signing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              signed ? Icons.check_circle_outline : Icons.event_available_outlined,
              size: 18,
            ),
      label: Text(signed ? '今日已签到' : '每日签到'),
    );
  }

  Future<void> _sign(BuildContext context) async {
    final result = await state.signDaily();
    if (!context.mounted) return;
    final text = switch (result.outcome) {
      SignOutcome.success =>
        result.message.trim().isEmpty ? '签到成功' : result.message.trim(),
      SignOutcome.alreadySigned => '今日已签到',
      SignOutcome.notLoggedIn => '登录已失效，请重新登录',
      SignOutcome.failed => result.message.trim().isEmpty ? '签到失败' : result.message.trim(),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    // 签到成功会加积分，顺手刷新一次账号信息。
    if (result.outcome == SignOutcome.success) {
      await state.loadMyProfile(force: true);
    }
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.brand),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
