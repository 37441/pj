import 'package:flutter/animation.dart';

/// 动效令牌。统一时长，避免各处 150/200/300 混用。
abstract final class AppMotion {
  /// 颜色、边框这类小变化。
  static const Duration fast = Duration(milliseconds: 120);

  /// 常规过渡：展开、切换。
  static const Duration normal = Duration(milliseconds: 200);

  /// 页面级动画。
  static const Duration slow = Duration(milliseconds: 320);

  /// 标准缓动。`Curves.easeOutCubic` 不是 const，只能给 final。
  static final Curve standard = Curves.easeOutCubic;

  /// 强调缓动。
  static final Curve emphasized = Curves.easeOutQuart;
}
