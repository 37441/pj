import 'package:flutter/services.dart';

import 'app_color_scheme.dart';

/// 系统状态栏样式。
///
/// 首页没有 AppBar，不会自动下发 overlay style，Android 就会退回主题默认的
/// `colorPrimaryDark`（`Theme.Light.NoTitleBar` 下是 #424242 灰条），
/// 直到切到带 AppBar 的页面才被改掉——这就是「首屏顶部灰条」的成因。
/// 这里统一下发：状态栏底色跟随应用明暗主题的画布色，图标亮度同步，
/// 并关掉系统的自动对比度蒙层。
abstract final class AppSystemUi {
  static SystemUiOverlayStyle styleFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: dark ? AppPalette.canvasDark : AppPalette.canvas,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
    );
  }
}
