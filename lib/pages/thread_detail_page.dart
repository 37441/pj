import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/post_view.dart';
import '../widgets/state_view.dart';

/// 帖子详情页：标题 + 楼层列表 + 分页。
class ThreadDetailPage extends StatefulWidget {
  const ThreadDetailPage({super.key, required this.tid, this.initialTitle});

  final int tid;
  final String? initialTitle;

  @override
  State<ThreadDetailPage> createState() => _ThreadDetailPageState();
}

class _ThreadDetailPageState extends State<ThreadDetailPage> {
  ThreadDetail? _detail;
  Object? _error;
  bool _loading = true;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(1));
  }

  Future<void> _load(int page) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = AppScope.read(context).api;
      final detail = await api.fetchThread(tid: widget.tid, page: page);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final title = detail?.title ?? widget.initialTitle ?? '帖子';
    return Scaffold(
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(_page),
            ),
        ],
      ),
      body: _buildBody(detail),
      bottomNavigationBar: detail == null ? null : _Pager(page: detail.page, onChanged: _load),
    );
  }

  Widget _buildBody(ThreadDetail? detail) {
    if (_loading && detail == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && detail == null) {
      return StateView(error: _error!, onRetry: () => _load(_page));
    }
    if (detail == null) {
      return const StateView(isEmpty: true, emptyText: '没有内容');
    }
    return RefreshIndicator(
      onRefresh: () => _load(_page),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        itemCount: detail.posts.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _ThreadHeader(detail: detail);
          }
          final post = detail.posts[index - 1];
          return PostCard(
            post: post,
            onAuthorTap: post.authorId == null
                ? null
                : () => Navigator.of(context).push(
                      AppRoutes.user(post.authorId!, name: post.author),
                    ),
          );
        },
      ),
    );
  }
}

class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({required this.detail});

  final ThreadDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = <String>[
      if (detail.forumName != null) detail.forumName!,
      if (detail.views != null) '查看 ${detail.views}',
      if (detail.replies != null) '回复 ${detail.replies}',
      if (detail.heat != null) '热度 ${detail.heat}',
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (detail.typeName != null && detail.typeName!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.brand.withAlpha(31),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    detail.typeName!,
                    style: theme.textTheme.labelSmall?.copyWith(color: AppColors.brand),
                  ),
                ),
              ),
            Text(detail.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (meta.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  meta.join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({required this.page, required this.onChanged});

  final PageInfo page;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    if (page.total <= 1) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: page.hasPrev ? () => onChanged(page.current - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${page.current} / ${page.total}'),
            IconButton(
              onPressed: page.hasNext ? () => onChanged(page.current + 1) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}
