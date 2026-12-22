import 'app_logger.dart';

/// 设置页「运行日志」副标题：条数与错误数。
String logSubtitle() {
  final entries = AppLog.entries;
  if (entries.isEmpty) return '暂无记录';
  final errors = AppLog.errorCount;
  return '${entries.length} 条${errors > 0 ? ' · $errors 条错误' : ''}';
}
