import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/logging/app_logger.dart';
import '../core/theme/app_theme.dart';

/// 日志查看页：现场排查用。
///
/// 目标很具体 —— 用户报「打不开」时，能在这里看到：
/// 请求了哪个地址、返回什么状态、解析在哪一步空了、异常堆栈是什么。
class LogPage extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  late List<LogEntry> _entries = AppLog.entries;
  LogLevel? _filter;
  bool _onlyErrors = false;

  @override
  void initState() {
    super.initState();
    // 增量刷新，不整表重建。
    AppLog.stream.listen((_) {
      if (!mounted) return;
      setState(() => _entries = AppLog.entries);
    });
  }

  List<LogEntry> get _visible {
    return _entries.where((entry) {
      if (_onlyErrors && !entry.isError) return false;
      if (_filter != null && entry.level != _filter) return false;
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('运行日志'),
        actions: [
          IconButton(
            tooltip: '复制全部',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: _copyAll,
          ),
          IconButton(
            tooltip: '清空',
            icon: const Icon(Icons.delete_outline),
            onPressed: _clear,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _FilterBar(
            onlyErrors: _onlyErrors,
            filter: _filter,
            onToggleErrors: () => setState(() => _onlyErrors = !_onlyErrors),
            onPick: (level) => setState(() => _filter = level),
          ),
        ),
      ),
      body: visible.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  _entries.isEmpty
                      ? '还没有日志。\n操作几下再回来看看。'
                      : '当前筛选条件下没有日志。',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 28),
              itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) => _LogTile(entry: visible[index]),
            ),
    );
  }

  Future<void> _copyAll() async {
    final text = await AppLog.exportAll();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 ${text.length} 字符日志')),
    );
  }

  Future<void> _clear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空日志？'),
        content: const Text('内存与已落盘的日志都会被删除，此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AppLog.clear();
    if (!mounted) return;
    setState(() => _entries = AppLog.entries);
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.onlyErrors,
    required this.filter,
    required this.onToggleErrors,
    required this.onPick,
  });

  final bool onlyErrors;
  final LogLevel? filter;
  final VoidCallback onToggleErrors;
  final ValueChanged<LogLevel?> onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: FilterChip(
              label: const Text('仅错误'),
              selected: onlyErrors,
              onSelected: (_) => onToggleErrors(),
            ),
          ),
          for (final level in LogLevel.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: FilterChip(
                label: Text(level.label),
                selected: filter == level,
                onSelected: (selected) => onPick(selected ? level : null),
              ),
            ),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.entry});

  final LogEntry entry;

  Color get _color => switch (entry.level) {
        LogLevel.debug => Colors.grey,
        LogLevel.info => AppColors.brand,
        LogLevel.warn => AppColors.warning,
        LogLevel.error => AppColors.danger,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      height: 1.35,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: _color.withAlpha(30),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  entry.level.short,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: _color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                entry.tag,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withAlpha(150),
                ),
              ),
              const Spacer(),
              Text(
                LogEntry.formatTimestamp(entry.time),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withAlpha(120),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(entry.message, style: mono),
          if (entry.details != null && entry.details!.isNotEmpty) ...[
            const SizedBox(height: 4),
            SelectableText(
              entry.details!,
              style: mono?.copyWith(color: theme.colorScheme.onSurface.withAlpha(170)),
            ),
          ],
          if (entry.stack != null && entry.stack!.isNotEmpty) ...[
            const SizedBox(height: 4),
            _StackBlock(text: entry.stack!),
          ],
        ],
      ),
    );
  }
}

/// 堆栈默认折叠：它很长，多数时候只需要知道「有堆栈」，需要时再展开。
class _StackBlock extends StatefulWidget {
  const _StackBlock({required this.text});

  final String text;

  @override
  State<_StackBlock> createState() => _StackBlockState();
}

class _StackBlockState extends State<_StackBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = widget.text.length > 160
        ? '${widget.text.substring(0, 160)}…'
        : widget.text;
    return InkWell(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              _expanded ? Icons.expand_more : Icons.chevron_right,
              size: 16,
              color: theme.colorScheme.onSurface.withAlpha(140),
            ),
            Expanded(
              child: Text(
                _expanded ? widget.text : preview,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'monospace',
                  color: theme.colorScheme.onSurface.withAlpha(140),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
