import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/link_launcher.dart';
import '../services/app_state.dart';
import '../widgets/site_image.dart';
import '../widgets/state_view.dart';

/// 我的：登录态卡片 + 功能入口。
class MePage extends StatelessWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final loggedIn = state.isLoggedIn;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: RefreshIndicator(
        onRefresh: state.refreshSession,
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
                    onTap: () => _toast(context, '请在底部「搜索」页搜索'),
                  ),
                  const Divider(height: 1, indent: 56),
                  _EntryTile(
                    icon: Icons.settings_outlined,
                    title: '设置',
                    subtitle: '主题、字号、关于',
                    onTap: () => Navigator.of(context).push(AppRoutes.settings()),
                  ),
                  const Divider(height: 1, indent: 56),
                  _EntryTile(
                    icon: Icons.bug_report_outlined,
                    title: '运行日志',
                    subtitle: '出错时在这里看原因',
                    onTap: () => Navigator.of(context).push(AppRoutes.logs()),
                  ),
                  const Divider(height: 1, indent: 56),
                  _EntryTile(
                    icon: Icons.open_in_browser,
                    title: '访问网页版',
                    subtitle: AppConfig.siteHost,
                    onTap: () => openWithSystem(AppConfig.baseUrl),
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

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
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
          const SizedBox(height: 14),
          Row(
            children: [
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
