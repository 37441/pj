import 'package:flutter/material.dart';

import 'app_color_scheme.dart';

export 'app_color_scheme.dart' show AppThemeTint, AppPalette;
import 'app_elevation.dart';
import 'app_motion.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

/// 兼容别名：语义色值都走这里。
///
/// 品牌色系（[brand] / [brandDark] / [brandSoft] / [brandSoftText] / [pillActive]）
/// 随用户在「设置 → 外观 → 主题色」里选中的 [AppThemeTint] 变化，
/// 其余固定色值来自 [AppPalette]。
///
/// 注意：品牌色系是 getter，不是 const，不能写在 `const` 表达式里。
abstract final class AppColors {
  static AppThemeTint _tint = AppThemeTint.defaultTint;

  /// 当前生效的主题色。
  static AppThemeTint get tint => _tint;

  /// 切换主题色（由设置服务 / bootstrap 调用）。
  static void applyTint(AppThemeTint tint) {
    _tint = tint;
  }

  static Color get brand => _tint.brand;
  static Color get brandDark => _tint.deep;
  static Color get brandSoft => _tint.tint;
  static Color get brandSoftText => _tint.onTint;
  static Color get pillActive => _tint.brand;
  static const Color accent = AppPalette.coral;
  static const Color success = AppPalette.kelp;
  static const Color warning = AppPalette.amber;
  static const Color danger = AppPalette.coralRed;
  static const Color textPrimary = AppPalette.inkStrong;
  static const Color textBody = AppPalette.inkBody;
  static const Color textMuted = AppPalette.inkMuted;
  static const Color lightBackground = AppPalette.canvas;
  static const Color lightSurface = AppPalette.surface;
  static const Color lightBorder = AppPalette.hairline;
  static const Color noticeBackground = AppPalette.surfaceMuted;
  static const Color darkBackground = AppPalette.canvasDark;
  static const Color darkSurface = AppPalette.surfaceDark;
  static const Color darkBorder = AppPalette.hairlineDark;
}

/// 主题构建。结构参照 Mtforum 的 `app_theme.dart`。
///
/// 注意：字段类型按 **Flutter 3.24** 写：`cardTheme` 取 `CardTheme`、
/// `tabBarTheme` 取 `TabBarTheme`、`dialogTheme` 取 `DialogTheme`。
/// Flutter 3.27 起这三个换成了 `XxxThemeData`，同时接受新类型；
/// 若日后升级 Flutter，需删掉 `cardTheme` / `tabBarTheme` 的赋值或改成新类名。
abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = isDark ? darkSchemeFor(AppColors.tint) : lightSchemeFor(AppColors.tint);

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? AppPalette.canvasDark : AppPalette.canvas,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final textTheme = AppTypography.textTheme(
      scheme.onSurface,
      scheme.onSurfaceVariant,
    );

    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppPalette.surfaceDark : AppPalette.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: AppTypography.title.copyWith(color: scheme.onSurface),
        iconTheme: IconThemeData(color: scheme.onSurface, size: 22),
        actionsIconTheme: IconThemeData(color: scheme.onSurface, size: 22),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? AppPalette.hairlineDark : AppPalette.hairline,
        thickness: 0.7,
        space: 0.7,
      ),
      cardTheme: CardTheme(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.allLg,
          side: BorderSide(
            color: isDark ? AppPalette.hairlineDark : AppPalette.hairline,
          ),
        ),
      ),
      tabBarTheme: TabBarTheme(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelStyle: AppTypography.itemTitle.copyWith(color: scheme.primary),
        unselectedLabelStyle: AppTypography.itemTitle.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.allLg),
        titleTextStyle: AppTypography.title.copyWith(color: scheme.onSurface),
        contentTextStyle: AppTypography.body.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppPalette.surfaceMutedDark : AppPalette.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.allMd,
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        hintStyle: TextStyle(
          color: isDark ? AppPalette.inkMutedDark : AppPalette.inkMuted,
          fontSize: 14,
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 46),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
          textStyle: AppTypography.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 46),
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.primary.withAlpha(90)),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
          textStyle: AppTypography.button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.allSm),
          textStyle: AppTypography.button,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? AppPalette.surfaceMutedDark : AppColors.tint.tint,
        labelStyle: AppTypography.caption.copyWith(color: scheme.onPrimaryContainer),
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.allPill),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppPalette.surfaceMutedDark : AppPalette.inkStrong,
        contentTextStyle: AppTypography.bodySmall.copyWith(color: AppPalette.inkInverse),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.allMd),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 500),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        titleTextStyle: AppTypography.itemTitle.copyWith(color: scheme.onSurface),
        subtitleTextStyle: AppTypography.caption.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        minVerticalPadding: AppSpacing.sm,
      ),
    );
  }

  /// 卡片外观（页面直接拿一个 BoxDecoration 用）。
  ///
  /// 不依赖 `ThemeData.cardTheme` 的类型差异，所以版本升级时不会炸。
  static BoxDecoration cardDecoration(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: AppRadius.allLg,
      border: Border.all(
        color: isDark ? AppPalette.hairlineDark : AppPalette.hairline,
      ),
      boxShadow: isDark ? null : AppElevation.card,
    );
  }

  /// 主色胶囊（选中态）。首页筛选条、底部导航都用它。
  static BoxDecoration pillDecoration(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.primary,
      borderRadius: AppRadius.allPill,
    );
  }
}

/// 常用组合：卡片容器。
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.card),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.borderRadius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final decoration = AppTheme.cardDecoration(context);
    final radius = borderRadius ?? AppRadius.allLg;

    return Container(
      margin: margin,
      decoration: decoration.copyWith(borderRadius: radius),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 动效常量聚合，方便页面引用。
abstract final class AppAnim {
  static const Duration fast = AppMotion.fast;
  static const Duration normal = AppMotion.normal;
  static const Duration slow = AppMotion.slow;
  static final Curve curve = AppMotion.standard;
}
