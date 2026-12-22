/// 间距令牌。统一用 4 的倍数，避免页面里散落 13、17 这类魔法数。
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// 页面左右统一边距。
  static const double page = 16;

  /// 卡片内边距。
  static const double card = 14;

  /// 列表项之间的间隔。
  static const double gap = 12;
}
