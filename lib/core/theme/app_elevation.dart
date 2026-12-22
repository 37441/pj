import 'package:flutter/material.dart';

/// 阴影令牌。浅色界面靠极淡阴影分层，不靠重投影。
abstract final class AppElevation {
  /// 卡片默认：几乎看不见的一层。
  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color(0x0A0B1B2B),
      blurRadius: 12,
      offset: Offset(0, 2),
    ),
  ];

  /// 悬浮元素（FAB、底部导航）。
  static const List<BoxShadow> floating = [
    BoxShadow(
      color: Color(0x140B1B2B),
      blurRadius: 20,
      offset: Offset(0, 6),
    ),
  ];

  /// 弹层。
  static const List<BoxShadow> overlay = [
    BoxShadow(
      color: Color(0x1F0B1B2B),
      blurRadius: 28,
      offset: Offset(0, 10),
    ),
  ];
}
