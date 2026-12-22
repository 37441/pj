import 'package:flutter/material.dart';

/// 配色取自 52pojie 论坛的 Discuz 模板，按新排版规范调整为灰蓝色系。
abstract final class AppColors {
  /// 主色：灰蓝。顶部图标、选中态、按钮。
  static const Color brand = Color(0xFF516E97);
  static const Color brandDark = Color(0xFF3B5984);

  /// 浅蓝标签底 + 文字
  static const Color brandSoft = Color(0xFFEAF0F8);
  static const Color brandSoftText = Color(0xFF3B5984);

  /// 胶囊选中态
  static const Color pillActive = Color(0xFF55749E);

  static const Color accent = Color(0xFFF26C4F);
  static const Color success = Color(0xFF2E9E5B);
  static const Color warning = Color(0xFFE6A23C);
  static const Color danger = Color(0xFFE5484D);

  /// 文字层级
  static const Color textPrimary = Color(0xFF111827);
  static const Color textBody = Color(0xFF4B5563);
  static const Color textMuted = Color(0xFF9CA3AF);

  static const Color lightBackground = Color(0xFFF4F6F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFEEF1F6);

  /// 公告卡片底色
  static const Color noticeBackground = Color(0xFFEDF2F8);

  static const Color darkBackground = Color(0xFF121417);
  static const Color darkSurface = Color(0xFF1B1E23);
  static const Color darkBorder = Color(0xFF2B3038);
}

abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  /// 注意：这里刻意不使用 `cardTheme` / `dialogTheme` / `tabBarTheme`。
  /// 这些字段的取值类型在 Flutter 3.27 起从 `XxxTheme` 换成了 `XxxThemeData`，
  /// 写死任一种都会让另一个版本编译失败。卡片外观改由 [AppCard] 统一给出。
  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? const Color(0xFF6FA8F5) : AppColors.brand,
      secondary: AppColors.accent,
      error: AppColors.danger,
      surface: isDark ? AppColors.darkSurface : AppColors.lightSurface,
    );

    final background = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppColors.darkSurface : AppColors.brand,
        foregroundColor: isDark ? scheme.onSurface : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: isDark ? scheme.onSurface : Colors.white,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 0.6, space: 0.6),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF23272E) : const Color(0xFFF0F2F5),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        hintStyle: TextStyle(color: scheme.onSurface.withAlpha(120), fontSize: 14),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primary.withAlpha(isDark ? 56 : 30),
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? scheme.primary : scheme.onSurface.withAlpha(166),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.primary : scheme.onSurface.withAlpha(166),
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  /// 卡片外观。不依赖 `ThemeData.cardTheme`，见 [_build] 的说明。
  static BoxDecoration cardDecoration(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.lightBorder),
    );
  }
}
