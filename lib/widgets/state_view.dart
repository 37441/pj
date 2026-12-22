import 'package:flutter/material.dart';

import '../core/logging/app_logger.dart';
import '../core/network/api_exception.dart';
import '../services/app_state.dart';

/// 把 [AppState] 挂到 widget 树上。
///
/// 用 [InheritedNotifier]：状态一变，依赖它的 widget 自动重建，
/// 不需要额外引入 provider/riverpod。
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope 未挂载');
    return scope!.notifier!;
  }

  /// 不订阅变化，只在回调里读取（避免无谓重建）。
  static AppState read(BuildContext context) {
    final element = context.getElementForInheritedWidgetOfExactType<AppScope>();
    final widget = element?.widget as AppScope?;
    assert(widget != null, 'AppScope 未挂载');
    return widget!.notifier!;
  }
}

/// 把异常翻译成能直接展示的文案。
String describeError(Object error) {
  if (error is ApiException) return error.userMessage;
  return error.toString();
}

/// 统一的错误/空/加载三态视图。
class StateView extends StatelessWidget {
  const StateView({
    super.key,
    this.loading = false,
    this.error,
    this.isEmpty = false,
    this.emptyText = '这里什么都没有',
    this.onRetry,
    this.child,
  });

  final bool loading;
  final Object? error;
  final bool isEmpty;
  final String emptyText;
  final VoidCallback? onRetry;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
      );
    }
    if (error != null) {
      final isAuth = error is ApiException && (error as ApiException).isUnauthorized;
      // 界面报错也落一条日志：用户看到错误的同时，日志里有同一时间点的记录。
      AppLog.e('ui', '界面错误：${describeError(error!)}', details: error.toString());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isAuth ? Icons.lock_outline : Icons.cloud_off_rounded,
                size: 44,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                describeError(error!),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('重试'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inbox_outlined, size: 44, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Text(emptyText, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      );
    }
    return child ?? const SizedBox.shrink();
  }
}
