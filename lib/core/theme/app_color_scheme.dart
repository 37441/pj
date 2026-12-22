import 'package:flutter/material.dart';

/// 配色方案：参照 Mtforum 的 `app_color_scheme.dart` 结构，
/// 每个语义角色都给出亮/暗两套值，组件只引用语义名，不写死色值。
///
/// 主色取「海洋蓝」：偏青的蓝，比原来的灰蓝更通透。
abstract final class AppPalette {
  // ── 品牌色阶 ────────────────────────────────────────────────
  /// 主色：海洋蓝。按钮、选中态、强调图标。
  static const Color ocean = Color(0xFF1B6FA8);

  /// 主色深一档：按下态、渐变末端。
  static const Color oceanDeep = Color(0xFF12507C);

  /// 主色浅一档：图表、次级强调。
  static const Color oceanLight = Color(0xFF4A9BCB);

  /// 极浅主色：标签底、选中胶囊背景。
  static const Color oceanTint = Color(0xFFE8F2F9);

  /// 选中胶囊上的文字。
  static const Color oceanOnTint = Color(0xFF155E8C);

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

/// 亮色方案。
const ColorScheme lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: AppPalette.ocean,
  onPrimary: AppPalette.inkInverse,
  primaryContainer: AppPalette.oceanTint,
  onPrimaryContainer: AppPalette.oceanOnTint,
  secondary: AppPalette.oceanLight,
  onSecondary: AppPalette.inkInverse,
  secondaryContainer: AppPalette.surfaceMuted,
  onSecondaryContainer: AppPalette.oceanOnTint,
  tertiary: AppPalette.coral,
  onTertiary: AppPalette.inkInverse,
  error: AppPalette.coralRed,
  onError: AppPalette.inkInverse,
  surface: AppPalette.surface,
  onSurface: AppPalette.inkStrong,
  surfaceContainerLowest: AppPalette.surface,
  surfaceContainerLow: Color(0xFFF8FBFD),
  surfaceContainer: AppPalette.surfaceMuted,
  surfaceContainerHigh: AppPalette.hairline,
  surfaceContainerHighest: Color(0xFFDCE6EF),
  onSurfaceVariant: AppPalette.inkBody,
  outline: AppPalette.hairline,
  outlineVariant: Color(0xFFEDF2F7),
  shadow: Color(0xFF0B1B2B),
  scrim: Color(0xFF0B1B2B),
  inverseSurface: AppPalette.inkStrong,
  onInverseSurface: AppPalette.inkInverse,
  inversePrimary: AppPalette.oceanLight,
);

/// 暗色方案。
const ColorScheme darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: AppPalette.oceanLight,
  onPrimary: Color(0xFF04263A),
  primaryContainer: Color(0xFF10405C),
  onPrimaryContainer: Color(0xFFCDE7F7),
  secondary: Color(0xFF7FB6D4),
  onSecondary: Color(0xFF04263A),
  secondaryContainer: AppPalette.surfaceMutedDark,
  onSecondaryContainer: Color(0xFFCDE7F7),
  tertiary: Color(0xFFFFA48D),
  onTertiary: Color(0xFF3A1206),
  error: Color(0xFFFF9A9E),
  onError: Color(0xFF40060A),
  surface: AppPalette.surfaceDark,
  onSurface: AppPalette.inkStrongDark,
  surfaceContainerLowest: Color(0xFF0B1014),
  surfaceContainerLow: Color(0xFF161C22),
  surfaceContainer: AppPalette.surfaceMutedDark,
  surfaceContainerHigh: AppPalette.hairlineDark,
  surfaceContainerHighest: Color(0xFF36414C),
  onSurfaceVariant: AppPalette.inkBodyDark,
  outline: AppPalette.hairlineDark,
  outlineVariant: Color(0xFF232B33),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: AppPalette.inkStrongDark,
  onInverseSurface: Color(0xFF111827),
  inversePrimary: AppPalette.ocean,
);
