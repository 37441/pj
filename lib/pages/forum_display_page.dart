import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/state_view.dart';
import '../widgets/thread_tile.dart';

/// 版块主题列表页（`forum.php?mod=forumdisplay&fid=`）。
class ForumDisplayPage extends StatefulWidget {
  const ForumDisplayPage({super.key, required this.fid, required this.boardName});

  final int fid;
  final String boardName;

  @override
  State<ForumDisplayPage> createState() => _ForumDisplayPageState();
}

class _ForumDisplayPageState extends State<ForumDisplayPage> {
  final ScrollController _controller = ScrollController();
  ThreadListResult? _result;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - 320) {
      _loadMore();
    }
  }

  Future<void> _load({required bool reset}) async {
    final api = AppScope.read(context).api;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
        _page = 1;
      }
    });
    try {
      final result = await api.fetchThreads(fid: widget.fid, page: _page);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  Future<void> _loadMore() async {
    final result = _result;
    if (result == null || _loadingMore || !result.page.hasNext) return;
    setState(() => _loadingMore = true);
    final api = AppScope.read(context).api;
    final next = _page + 1;
    try {
      final more = await api.fetchThreads(fid: widget.fid, page: next);
      if (!mounted) return;
      setState(() {
        _page = next;
        _result = ThreadListResult(
          threads: [...result.threads, ...more.threads],
          page: more.page,
          forumName: more.forumName ?? result.forumName,
        );
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _toast('加载下一页失败');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final threads = _result?.threads ?? const <ThreadSummary>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(_result?.forumName ?? widget.boardName),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () => _load(reset: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: StateView(
          loading: _loading,
          error: _error,
          isEmpty: threads.isEmpty,
          emptyText: '这个版块暂时没有主题',
          onRetry: () => _load(reset: true),
          child: ListView.separated(
            controller: _controller,
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: threads.length + (_loadingMore ? 1 : 0),
            separatorBuilder: (_, __) => const Divider(height: 1, thickness: 0.6),
            itemBuilder: (context, index) {
              if (index >= threads.length) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                  ),
                );
              }
              final thread = threads[index];
              return ThreadTile(
                thread: thread,
                onTap: () => Navigator.of(context).push(
                  AppRoutes.thread(thread.tid, title: thread.title),
                ),
              );
            },
          ),
        ),
      ),
      bottomNavigationBar: _result == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '第 ${_result!.page.current} / ${_result!.page.total} 页',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: _result!.page.hasPrev ? () {
                        setState(() => _page = (_page - 1).clamp(1, 9999));
                        _load(reset: false);
                      } : null,
                      child: const Text('上一页'),
                    ),
                    TextButton(
                      onPressed: _result!.page.hasNext ? () {
                        setState(() => _page = _page + 1);
                        _load(reset: false);
                      } : null,
                      child: const Text('下一页'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// 版块索引页：首页「版块」tab 用。
class ForumIndexView extends StatelessWidget {
  const ForumIndexView({super.key, required this.groups, required this.onOpen});

  final List<ForumGroup> groups;
  final void Function(ForumBoard board) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(
                group.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.brand,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...group.boards.map((board) => _BoardRow(board: board, onOpen: onOpen)),
          ],
        );
      },
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.board, required this.onOpen});

  final ForumBoard board;
  final void Function(ForumBoard board) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _parseColor(board.color) ?? theme.colorScheme.onSurface;
    return InkWell(
      onTap: () => onOpen(board),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 34,
              decoration: BoxDecoration(
                color: color.withAlpha(200),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    board.name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  if (board.description != null && board.description!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        board.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withAlpha(140),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (board.threadCount != null)
                  Text(
                    '${board.threadCount} 主题',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                if (board.todayCount != null && board.todayCount! > 0)
                  Text(
                    '今日 ${board.todayCount}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: AppColors.accent,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Color? _parseColor(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cleaned = raw.replaceAll('#', '').trim();
    if (cleaned.length != 6) return null;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
  }
}

/// 统一的「加载失败」提示，供各页面复用。
Widget buildErrorView(BuildContext context, Object error, VoidCallback retry) {
  if (error is ApiException) {
    return StateView(error: error, onRetry: retry);
  }
  return StateView(error: error, onRetry: retry);
}
