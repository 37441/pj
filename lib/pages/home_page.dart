import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_theme.dart';
import '../data/api/forum_api.dart' show GuideView;
import '../data/models/models.dart';
import '../widgets/state_view.dart';
import '../widgets/thread_tile.dart';

/// 首页：门户精选 + 最新发表导读。
///
/// 52pojie 的门户页（portal.php）提供「最新公告 / 本周热帖 / 脱壳破解」等
/// 编辑精选块，比纯列表更有阅读价值，所以首页先铺门户块，再挂导读列表。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<_HomeData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_HomeData> _load() async {
    final api = AppScope.read(context).api;
    // 门户块失败不该让整个首页白屏，导读列表才是主体。
    List<PortalBlock> blocks = const [];
    try {
      blocks = await api.fetchPortal();
    } on ApiException {
      blocks = const [];
    }
    final guide = await api.fetchGuide(view: GuideView.hot);
    return _HomeData(blocks: blocks, threads: guide.threads);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    await future.then<void>((_) {}).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('吾爱破解'),
        actions: [
          IconButton(
            tooltip: '排行榜',
            icon: const Icon(Icons.leaderboard_outlined),
            onPressed: () => Navigator.of(context).push(AppRoutes.ranklist()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<_HomeData>(
          future: _future,
          builder: (context, snapshot) {
            return StateView(
              loading: snapshot.connectionState == ConnectionState.waiting,
              error: snapshot.hasError ? snapshot.error : null,
              onRetry: _refresh,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (snapshot.hasData) ...[
                    if (snapshot.data!.blocks.isNotEmpty)
                      _PortalSection(blocks: snapshot.data!.blocks),
                    _SectionHeader(
                      title: '热门主题',
                      trailing: '最新发表',
                      onTap: () => _switchToGuide(GuideView.newThread),
                    ),
                    ...snapshot.data!.threads.map(
                      (thread) => Column(
                        children: [
                          ThreadTile(
                            thread: thread,
                            showForum: true,
                            onTap: () => Navigator.of(context)
                                .push(AppRoutes.thread(thread.tid, title: thread.title)),
                          ),
                          const Divider(height: 1, indent: 14, endIndent: 14),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _switchToGuide(GuideView view) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GuidePage(view: view)),
    );
  }
}

class _HomeData {
  const _HomeData({required this.blocks, required this.threads});

  final List<PortalBlock> blocks;
  final List<ThreadSummary> threads;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing, this.onTap});

  final String title;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 8, 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: AppColors.brand,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const Spacer(),
          if (trailing != null)
            TextButton(
              onPressed: onTap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(trailing!, style: const TextStyle(fontSize: 12)),
                  const Icon(Icons.chevron_right, size: 16),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 门户精选块：横向滚动卡片。
class _PortalSection extends StatelessWidget {
  const _PortalSection({required this.blocks});

  final List<PortalBlock> blocks;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks.map((block) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(title: block.title),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: block.items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = block.items[index];
                  return _PortalCard(item: item);
                },
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

class _PortalCard extends StatelessWidget {
  const _PortalCard({required this.item});

  final PortalItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 210,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: item.tid == null
            ? null
            : () => Navigator.of(context).push(AppRoutes.thread(item.tid!, title: item.title)),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: AppTheme.cardDecoration(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
              ),
              const Spacer(),
              if (item.summary != null)
                Text(
                  item.summary!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withAlpha(140),
                      ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 导读列表页（最新发表 / 最新回复 / 热门）。
class GuidePage extends StatefulWidget {
  const GuidePage({super.key, required this.view});

  final GuideView view;

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  late Future<ThreadListResult> _future;

  @override
  void initState() {
    super.initState();
    _future = AppScope.read(context).api.fetchGuide(view: widget.view);
  }

  Future<void> _reload() async {
    final future = AppScope.read(context).api.fetchGuide(view: widget.view);
    setState(() => _future = future);
    await future.then<void>((_) {}).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.view.label)),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<ThreadListResult>(
          future: _future,
          builder: (context, snapshot) {
            final data = snapshot.data;
            return StateView(
              loading: snapshot.connectionState == ConnectionState.waiting,
              error: snapshot.hasError ? snapshot.error : null,
              isEmpty: data != null && data.threads.isEmpty,
              onRetry: _reload,
              child: ListView.separated(
                itemCount: data?.threads.length ?? 0,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 14, endIndent: 14),
                itemBuilder: (context, index) {
                  final thread = data!.threads[index];
                  return ThreadTile(
                    thread: thread,
                    showForum: true,
                    onTap: () => Navigator.of(context)
                        .push(AppRoutes.thread(thread.tid, title: thread.title)),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
