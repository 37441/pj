import 'package:flutter/painting.dart';

/// 圆角令牌。参照 Mtforum 的 `app_radius.dart`。
abstract final class AppRadius {
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 26;
  static const double pill = 999;

  static const Radius rXs = Radius.circular(xs);
  static const Radius rSm = Radius.circular(sm);
  static const Radius rMd = Radius.circular(md);
  static const Radius rLg = Radius.circular(lg);
  static const Radius rXl = Radius.circular(xl);
  static const Radius rPill = Radius.circular(pill);

  static const BorderRadius allXs = BorderRadius.all(rXs);
  static const BorderRadius allSm = BorderRadius.all(rSm);
  static const BorderRadius allMd = BorderRadius.all(rMd);
  static const BorderRadius allLg = BorderRadius.all(rLg);
  static const BorderRadius allXl = BorderRadius.all(rXl);
  static const BorderRadius allPill = BorderRadius.all(rPill);
}
