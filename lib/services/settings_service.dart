import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_theme.dart';

/// 本地设置。全部走 SharedPreferences，键名集中在这里，避免散落。
class SettingsService extends ChangeNotifier {
  SettingsService._(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsService> create() async {
    final prefs = await SharedPreferences.getInstance();
    // 主题色要在首帧前生效，否则第一帧会闪一下默认色。
    AppColors.applyTint(AppThemeTint.byId(prefs.getString(_kThemeTint)));
    return SettingsService._(prefs);
  }

  static const _kDarkMode = 'dark_mode';
  static const _kThemeTint = 'theme_tint';
  static const _kFontScale = 'font_scale';
  static const _kImageQuality = 'image_quality';
  static const _kShowSignature = 'show_signature';
  static const _kLastFid = 'last_fid';
  static const _kGuideView = 'guide_view';
  static const _kVerboseLog = 'verbose_log';
  static const _kAutoSign = 'auto_sign';
  static const _kLastSignDate = 'last_sign_date';

  /// 深色模式：跟随系统 / 强制浅色 / 强制深色。
  ThemeMode get themeMode {
    final raw = _prefs.getString(_kDarkMode);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_kDarkMode, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
    notifyListeners();
  }

  /// 主题色（海洋蓝 / 松石绿 / 暖阳橙 / 樱粉 / 暮紫 / 石墨蓝）。
  AppThemeTint get themeTint => AppThemeTint.byId(_prefs.getString(_kThemeTint));

  Future<void> setThemeTint(AppThemeTint tint) async {
    await _prefs.setString(_kThemeTint, tint.id);
    AppColors.applyTint(tint);
    notifyListeners();
  }

  /// 正文字号缩放（0.85 ~ 1.4）。
  double get fontScale {
    final value = _prefs.getDouble(_kFontScale);
    if (value == null) return 1.0;
    return value.clamp(0.85, 1.4);
  }

  Future<void> setFontScale(double scale) async {
    await _prefs.setDouble(_kFontScale, scale.clamp(0.85, 1.4));
    notifyListeners();
  }

  /// 图片质量：true 时优先加载原图，false 用缩略图。
  bool get preferOriginalImage => _prefs.getBool(_kImageQuality) ?? false;

  Future<void> setPreferOriginalImage(bool value) async {
    await _prefs.setBool(_kImageQuality, value);
    notifyListeners();
  }

  /// 是否显示签名（占位，当前版本解析器未提取签名）。
  bool get showSignature => _prefs.getBool(_kShowSignature) ?? false;

  Future<void> setShowSignature(bool value) async {
    await _prefs.setBool(_kShowSignature, value);
    notifyListeners();
  }

  int? get lastFid => _prefs.getInt(_kLastFid);

  Future<void> setLastFid(int fid) async {
    await _prefs.setInt(_kLastFid, fid);
  }

  String get guideView => _prefs.getString(_kGuideView) ?? 'newthread';

  Future<void> setGuideView(String view) async {
    await _prefs.setString(_kGuideView, view);
    notifyListeners();
  }

  /// 详细日志：开启后记录每个请求的 URL/耗时/大小。
  ///
  /// 默认关闭以便日常使用不刷屏；排查问题时在设置里打开。
  bool get verboseLog => _prefs.getBool(_kVerboseLog) ?? false;

  Future<void> setVerboseLog(bool value) async {
    await _prefs.setBool(_kVerboseLog, value);
    notifyListeners();
  }

  /// 每日首开自动签到（默认开启）。
  bool get autoSign => _prefs.getBool(_kAutoSign) ?? true;

  Future<void> setAutoSign(bool value) async {
    await _prefs.setBool(_kAutoSign, value);
    notifyListeners();
  }

  /// 最近一次签到（成功或已签过）的本地日期，格式 `yyyy-MM-dd`。
  String? get lastSignDate => _prefs.getString(_kLastSignDate);

  Future<void> setLastSignDate(String date) async {
    await _prefs.setString(_kLastSignDate, date);
  }
}
