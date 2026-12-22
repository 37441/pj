import 'package:flutter/foundation.dart';

import 'app_logger.dart';

/// 把崩溃/未捕获异常接进 [AppLogger]。
///
/// 不接管的话，Flutter 的框架错误只会在 `flutter run` 的控制台出现，
/// 用户手机上什么都看不到 —— 这正是「加个日志」要解决的问题。
class ErrorReporter {
  ErrorReporter._();

  static bool _installed = false;

  /// 接管 Flutter 框架错误、未捕获异步错误。幂等，重复调用无副作用。
  static void install() {
    if (_installed) return;
    _installed = true;

    final previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      AppLog.e(
        'ui',
        details.exceptionAsString(),
        details: _contextOf(details),
        stack: details.stack,
      );
      previous?.call(details);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      AppLog.e('async', '未捕获的异步异常', error: error, stack: stack);
      // 返回 false 保持系统默认行为（方便 debug 模式看到红屏）。
      return false;
    };
  }

  /// 手动上报一次异常（业务 catch 里想留档时用）。
  static void report(String tag, Object error, [StackTrace? stack, String? details]) {
    AppLog.e(tag, '异常', error: error, stack: stack, details: details);
  }

  static String? _contextOf(FlutterErrorDetails details) {
    final library = details.library;
    final context = details.context?.toDescription();
    final parts = <String>[
      if (library != null) 'library=$library',
      if (context != null) context,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
