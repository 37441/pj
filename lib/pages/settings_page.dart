import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/config/app_config.dart';
import '../core/logging/app_logger.dart';
import '../core/logging/log_summary.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/link_launcher.dart';
import '../services/settings_service.dart';
import '../widgets/state_view.dart';

/// 设置页：外观、正文、缓存与关于。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: AnimatedBuilder(
        animation: settings,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
            children: [
              _SectionTitle('外观'),
              _Card(
                child: Column(
                  children: [
                    _ThemeModeTile(settings: settings),
                    const Divider(height: 1, indent: 16),
                    _TintTile(settings: settings),
                    const Divider(height: 1, indent: 16),
                    _FontScaleTile(settings: settings),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle('阅读'),
              _Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.preferOriginalImage,
                      onChanged: settings.setPreferOriginalImage,
                      title: const Text('优先加载原图'),
                      subtitle: const Text('关闭时按站点缩略图加载，省流量'),
                    ),
                    const Divider(height: 1, indent: 16),
                    SwitchListTile(
                      value: settings.showSignature,
                      onChanged: settings.setShowSignature,
                      title: const Text('显示签名'),
                      subtitle: const Text('当前解析器未提取签名，开启暂无效果'),
                    ),
                    const Divider(height: 1, indent: 16),
                    SwitchListTile(
                      value: settings.autoSign,
                      onChanged: settings.setAutoSign,
                      title: const Text('每日自动签到'),
                      subtitle: const Text('每天首次打开且已登录时自动完成签到'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle('排查'),
              _Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.verboseLog,
                      onChanged: (value) {
                        settings.setVerboseLog(value);
                        AppLog.setMinLevel(value ? LogLevel.debug : LogLevel.info);
                        AppLog.i('app', '日志级别切换为${value ? '详细' : '常规'}');
                      },
                      title: const Text('详细日志'),
                      subtitle: const Text('记录每个请求的地址、耗时与大小；排查问题时再打开'),
                    ),
                    const Divider(height: 1, indent: 16),
                    ListTile(
                      leading: const Icon(Icons.bug_report_outlined),
                      title: const Text('运行日志'),
                      subtitle: Text(logSubtitle()),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(AppRoutes.logs()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SectionTitle('关于'),
              _Card(
                child: Column(
                  children: [
                    const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('版本'),
                      subtitle: Text(AppConfig.appVersion),
                    ),
                    const Divider(height: 1, indent: 16),
                    ListTile(
                      leading: const Icon(Icons.link),
                      title: const Text('访问网页版'),
                      subtitle: const Text(AppConfig.siteHost),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => openWithSystem(AppConfig.baseUrl),
                    ),
                    const Divider(height: 1, indent: 16),
                    const ListTile(
                      leading: Icon(Icons.privacy_tip_outlined),
                      title: Text('数据说明'),
                      subtitle: Text(
                        '本应用是非官方客户端，所有内容来自吾爱破解论坛网页；'
                        '登录凭据仅以 Cookie 形式保存在本机，不会上传到任何第三方。',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withAlpha(140),
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: AppTheme.cardDecoration(context),
      child: child,
    );
  }
}

class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({required this.settings});

  final SettingsService settings;

  static const _labels = <ThemeMode, String>{
    ThemeMode.system: '跟随系统',
    ThemeMode.light: '浅色',
    ThemeMode.dark: '深色',
  };

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.brightness_6_outlined),
      title: const Text('主题'),
      subtitle: Text(_labels[settings.themeMode] ?? '跟随系统'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showModalBottomSheet<ThemeMode>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in _labels.entries)
                  RadioListTile<ThemeMode>(
                    value: entry.key,
                    groupValue: settings.themeMode,
                    title: Text(entry.value),
                    onChanged: (value) => Navigator.of(sheetContext).pop(value),
                  ),
              ],
            ),
          ),
        );
        if (picked != null) await settings.setThemeMode(picked);
      },
    );
  }
}

/// 主题色选择：海洋蓝 / 松石绿 / 暖阳橙 / 樱粉 / 暮紫 / 石墨蓝。
class _TintTile extends StatelessWidget {
  const _TintTile({required this.settings});

  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = settings.themeTint;
    return ListTile(
      leading: const Icon(Icons.palette_outlined),
      title: const Text('主题色'),
      subtitle: const Text('影响按钮、选中态与强调色'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: current.brand,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(current.label, style: theme.textTheme.bodyMedium),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: () async {
        final picked = await showModalBottomSheet<AppThemeTint>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) {
            final active = settings.themeTint;
            final sheetTheme = Theme.of(sheetContext);
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '主题色',
                      style: sheetTheme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  for (final tint in AppThemeTint.all)
                    ListTile(
                      leading: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: tint.brand,
                          shape: BoxShape.circle,
                          border: Border.all(color: tint.tint, width: 3),
                        ),
                      ),
                      title: Text(tint.label),
                      trailing: tint.id == active.id
                          ? Icon(Icons.check_circle, color: tint.brand)
                          : null,
                      onTap: () => Navigator.of(sheetContext).pop(tint),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
        if (picked != null) await settings.setThemeTint(picked);
      },
    );
  }
}

class _FontScaleTile extends StatelessWidget {
  const _FontScaleTile({required this.settings});

  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    final scale = settings.fontScale;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.format_size, size: 20),
              const SizedBox(width: 12),
              const Text('正文字号'),
              const Spacer(),
              Text(
                '${(scale * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          Slider(
            value: scale,
            min: 0.85,
            max: 1.4,
            divisions: 11,
            label: '${(scale * 100).round()}%',
            onChanged: settings.setFontScale,
          ),
        ],
      ),
    );
  }
}
