import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/site_image.dart';
import '../widgets/state_view.dart';

/// 用户主页：昵称、用户组、发帖数、积分、注册时间。
///
/// `home.php?mod=space` 对游客有一定限制，被站点拦住时按提示展示，
/// 不做重试风暴。
class UserPage extends StatefulWidget {
  const UserPage({super.key, required this.uid, this.initialName});

  final int uid;
  final String? initialName;

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  UserProfile? _profile;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await AppScope.read(context).api.fetchUserProfile(widget.uid);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(title: Text(profile?.name ?? widget.initialName ?? '用户主页')),
      body: StateView(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: profile == null
            ? const SizedBox.shrink()
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: AppTheme.cardDecoration(context),
                      child: Row(
                        children: [
                          UserAvatar(url: profile.avatar, size: 64),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                if (profile.groupTitle != null) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.brand.withAlpha(24),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      profile.groupTitle!,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: AppColors.brand),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  'UID ${profile.uid}',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: theme.hintColor),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      decoration: AppTheme.cardDecoration(context),
                      child: Column(
                        children: [
                          _InfoRow(
                            icon: Icons.article_outlined,
                            label: '发帖数',
                            value: profile.posts?.toString() ?? '—',
                          ),
                          _InfoRow(
                            icon: Icons.stars_outlined,
                            label: '积分',
                            value: profile.credits ?? '—',
                          ),
                          _InfoRow(
                            icon: Icons.place_outlined,
                            label: '所在地',
                            value: profile.location ?? '—',
                          ),
                          _InfoRow(
                            icon: Icons.event_available_outlined,
                            label: '注册时间',
                            value: profile.registrationTime ?? '—',
                          ),
                          _InfoRow(
                            icon: Icons.schedule_outlined,
                            label: '最后访问',
                            value: profile.lastActive ?? '—',
                            showDivider: false,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(context).push(
                          AppRoutes.board(0, ''),
                        );
                      },
                      icon: const Icon(Icons.open_in_browser, size: 18),
                      label: const Text('在网页版查看完整资料'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '提示：${AppConfig.siteName}的空间页对游客有访问限制，'
                      '部分资料可能需要登录后才完整显示。',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.outline),
              const SizedBox(width: 12),
              Text(label, style: theme.textTheme.bodyMedium),
              const Spacer(),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                ),
              ),
            ],
          ),
        ),
        if (showDivider) const Divider(height: 1, indent: 46),
      ],
    );
  }
}
