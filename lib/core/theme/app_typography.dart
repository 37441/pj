import 'package:flutter/material.dart';

/// 排版令牌。参照 Mtforum 的 `app_typography.dart`。
///
/// 只定义字号/字重/行高，颜色留给 Theme 的 textTheme。
abstract final class AppTypography {
  static const String _fallback = 'sans-serif';

  static const TextStyle _base = TextStyle(
    fontFamily: _fallback,
    height: 1.4,
    letterSpacing: 0,
  );

  /// 页面大标题（论坛名、页头主标题）。
  static final TextStyle headline = _base.copyWith(
    fontSize: 21,
    fontWeight: FontWeight.w800,
    height: 1.25,
  );

  /// 区块标题。
  static final TextStyle title = _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// 列表项标题（帖子标题）。
  static final TextStyle itemTitle = _base.copyWith(
    fontSize: 15.5,
    fontWeight: FontWeight.w600,
    height: 1.38,
  );

  /// 正文。
  static final TextStyle body = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.55,
  );

  /// 次级正文（摘要）。
  static final TextStyle bodySmall = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  /// 标签、元信息（时间、回复数）。
  static final TextStyle caption = _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  /// 按钮文字。
  static final TextStyle button = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  /// 数字徽标。
  static final TextStyle badge = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  /// 构建完整 TextTheme。
  static TextTheme textTheme(Color onSurface, Color onSurfaceVariant) {
    TextStyle c(TextStyle s) => s.copyWith(color: onSurface);
    TextStyle m(TextStyle s) => s.copyWith(color: onSurfaceVariant);

    return TextTheme(
      headlineSmall: c(headline),
      titleLarge: c(headline),
      titleMedium: c(title),
      titleSmall: c(itemTitle),
      bodyLarge: c(body),
      bodyMedium: c(body),
      bodySmall: m(bodySmall),
      labelLarge: c(button),
      labelMedium: m(caption),
      labelSmall: m(caption),
    );
  }
}
