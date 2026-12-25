import 'package:flutter/material.dart';

/// 一套「主题色」：决定主色及派生色阶。
///
/// 固定色（文字、表面、状态色）仍由 [AppPalette] 提供；
/// 用户在「设置 → 外观 → 主题色」里选中的就是这里的 [id]。
class AppThemeTint {
  const AppThemeTint({
    required this.id,
    required this.label,
    required this.brand,
    required this.deep,
    required this.light,
    required this.tint,
    required this.onTint,
  });

  /// 持久化用的 id。
  final String id;

  /// 设置页显示名。
  final String label;

  /// 主色：按钮、选中态、强调图标。
  final Color brand;

  /// 主色深一档：按下态、渐变末端。
  final Color deep;

  /// 主色浅一档：暗色模式主色、次级强调。
  final Color light;

  /// 极浅主色：标签底、选中胶囊背景。
  final Color tint;

  /// 浅底上的主色文字。
  final Color onTint;

  /// 全部可选主题色，第一项为默认。
  static const List<AppThemeTint> all = <AppThemeTint>[
    AppThemeTint(
      id: 'ocean',
      label: '海洋蓝',
      brand: Color(0xFF1B6FA8),
      deep: Color(0xFF12507C),
      light: Color(0xFF4A9BCB),
      tint: Color(0xFFE8F2F9),
      onTint: Color(0xFF155E8C),
    ),
    AppThemeTint(
      id: 'jade',
      label: '松石绿',
      brand: Color(0xFF1F8A70),
      deep: Color(0xFF146656),
      light: Color(0xFF4DB69B),
      tint: Color(0xFFE3F4EF),
      onTint: Color(0xFF14685A),
    ),
    AppThemeTint(
      id: 'sunset',
      label: '暖阳橙',
      brand: Color(0xFFD9722B),
      deep: Color(0xFFA9541B),
      light: Color(0xFFF0A063),
      tint: Color(0xFFFDF1E7),
      onTint: Color(0xFF9A4E1A),
    ),
    AppThemeTint(
      id: 'rose',
      label: '樱粉',
      brand: Color(0xFFC6476E),
      deep: Color(0xFF97304F),
      light: Color(0xFFE27A9B),
      tint: Color(0xFFFCEAF0),
      onTint: Color(0xFF8F2F4C),
    ),
    AppThemeTint(
      id: 'violet',
      label: '暮紫',
      brand: Color(0xFF6D5BD0),
      deep: Color(0xFF4E3FA3),
      light: Color(0xFF9385E4),
      tint: Color(0xFFEEECFB),
      onTint: Color(0xFF4A3C9C),
    ),
    AppThemeTint(
      id: 'slate',
      label: '石墨蓝',
      brand: Color(0xFF4A5C6E),
      deep: Color(0xFF33414F),
      light: Color(0xFF7B8EA1),
      tint: Color(0xFFE9EEF3),
      onTint: Color(0xFF35434F),
    ),
  ];

  static const AppThemeTint defaultTint = AppThemeTint(
    id: 'ocean',
    label: '海洋蓝',
    brand: Color(0xFF1B6FA8),
    deep: Color(0xFF12507C),
    light: Color(0xFF4A9BCB),
    tint: Color(0xFFE8F2F9),
    onTint: Color(0xFF155E8C),
  );

  /// 按 id 找主题色；找不到（老配置 / 脏数据）回落到默认。
  static AppThemeTint byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return defaultTint;
  }
}

/// 固定调色板：文字、表面、状态色与辅助色，不随主题色变化。
abstract final class AppPalette {
  // ── 辅助色 ──────────────────────────────────────────────────
  static const Color coral = Color(0xFFF26C4F);
  static const Color kelp = Color(0xFF2E9E5B);
  static const Color amber = Color(0xFFE6A23C);
  static const Color coralRed = Color(0xFFE5484D);

  // ── 文字 ────────────────────────────────────────────────────
  static const Color inkStrong = Color(0xFF111827);
  static const Color inkBody = Color(0xFF4B5563);
  static const Color inkMuted = Color(0xFF9CA3AF);
  static const Color inkInverse = Color(0xFFFFFFFF);

  static const Color inkStrongDark = Color(0xFFF3F4F6);
  static const Color inkBodyDark = Color(0xFFCBD2DA);
  static const Color inkMutedDark = Color(0xFF8B939E);

  // ── 表面 ────────────────────────────────────────────────────
  static const Color canvas = Color(0xFFF2F6FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEDF2F8);
  static const Color hairline = Color(0xFFE3EBF3);

  static const Color canvasDark = Color(0xFF0F1418);
  static const Color surfaceDark = Color(0xFF1A2026);
  static const Color surfaceMutedDark = Color(0xFF232B33);
  static const Color hairlineDark = Color(0xFF2C353E);

  // ── 状态 ────────────────────────────────────────────────────
  static const Color danger = coralRed;
  static const Color warning = amber;
  static const Color success = kelp;
}

/// 按主题色生成亮色方案。
ColorScheme lightSchemeFor(AppThemeTint tint) {
  return ColorScheme(
    brightness: Brightness.light,
    primary: tint.brand,
    onPrimary: AppPalette.inkInverse,
    primaryContainer: tint.tint,
    onPrimaryContainer: tint.onTint,
    secondary: tint.light,
    onSecondary: AppPalette.inkInverse,
    secondaryContainer: AppPalette.surfaceMuted,
    onSecondaryContainer: tint.onTint,
    tertiary: AppPalette.coral,
    onTertiary: AppPalette.inkInverse,
    error: AppPalette.coralRed,
    onError: AppPalette.inkInverse,
    surface: AppPalette.surface,
    onSurface: AppPalette.inkStrong,
    surfaceContainerLowest: AppPalette.surface,
    surfaceContainerLow: const Color(0xFFF8FBFD),
    surfaceContainer: AppPalette.surfaceMuted,
    surfaceContainerHigh: AppPalette.hairline,
    surfaceContainerHighest: const Color(0xFFDCE6EF),
    onSurfaceVariant: AppPalette.inkBody,
    outline: AppPalette.hairline,
    outlineVariant: const Color(0xFFEDF2F7),
    shadow: const Color(0xFF0B1B2B),
    scrim: const Color(0xFF0B1B2B),
    inverseSurface: AppPalette.inkStrong,
    onInverseSurface: AppPalette.inkInverse,
    inversePrimary: tint.light,
  );
}

/// 按主题色生成暗色方案（从同一套主题色派生，深色下主色提亮）。
ColorScheme darkSchemeFor(AppThemeTint tint) {
  final onPrimary = Color.lerp(tint.deep, Colors.black, 0.45)!;
  final primaryContainer = Color.lerp(tint.brand, Colors.black, 0.62)!;
  final secondary = Color.lerp(tint.light, Colors.white, 0.35)!;
  return ColorScheme(
    brightness: Brightness.dark,
    primary: tint.light,
    onPrimary: onPrimary,
    primaryContainer: primaryContainer,
    onPrimaryContainer: tint.tint,
    secondary: secondary,
    onSecondary: onPrimary,
    secondaryContainer: AppPalette.surfaceMutedDark,
    onSecondaryContainer: tint.tint,
    tertiary: const Color(0xFFFFA48D),
    onTertiary: const Color(0xFF3A1206),
    error: const Color(0xFFFF9A9E),
    onError: const Color(0xFF40060A),
    surface: AppPalette.surfaceDark,
    onSurface: AppPalette.inkStrongDark,
    surfaceContainerLowest: const Color(0xFF0B1014),
    surfaceContainerLow: const Color(0xFF161C22),
    surfaceContainer: AppPalette.surfaceMutedDark,
    surfaceContainerHigh: AppPalette.hairlineDark,
    surfaceContainerHighest: const Color(0xFF36414C),
    onSurfaceVariant: AppPalette.inkBodyDark,
    outline: AppPalette.hairlineDark,
    outlineVariant: const Color(0xFF232B33),
    shadow: const Color(0xFF000000),
    scrim: const Color(0xFF000000),
    inverseSurface: AppPalette.inkStrongDark,
    onInverseSurface: const Color(0xFF111827),
    inversePrimary: tint.brand,
  );
}

/// 兼容旧引用：默认（海洋蓝）亮/暗方案。
final ColorScheme lightScheme = lightSchemeFor(AppThemeTint.defaultTint);
final ColorScheme darkScheme = darkSchemeFor(AppThemeTint.defaultTint);
