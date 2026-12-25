import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/theme/app_theme.dart';
import '../data/api/forum_api.dart';
import '../data/models/models.dart';
import '../widgets/author_avatar.dart';
import '../widgets/state_view.dart';
import 'search_page.dart';

/// 首页：公告轮播 + 分类筛选 + 帖子信息流。
///
/// 视觉规范（来自设计稿）：
/// - 背景 #F4F6F9，卡片白底 16px 圆角 + 1px #EEF1F6 描边
/// - 主色灰蓝 #516E97，选中态胶囊 #55749E
/// - 标题 16px 粗体 #111827，正文 14px #4B5563，辅助 12px #9CA3AF
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  GuideView _view = GuideView.newThread;

  /// 板块筛选；null 表示全部板块（走全站导读）。
  HomeBoard? _board;
  late Future<ThreadListResult> _future;

  List<PortalItem> _notices = const [];

  @override
  void initState() {
    super.initState();
    _future = _load();
    _loadNotices();
  }

  Future<ThreadListResult> _load() {
    final api = AppScope.read(context).api;
    final board = _board;
    if (board == null) return api.fetchGuide(view: _view);
    // 选中板块后：最新 / 回复 / 热门 / 精华 映射成该版块的排序与精华筛选。
    return api.fetchBoardThreads(fid: board.fid, view: _view);
  }

  Future<void> _loadNotices() async {
    try {
      final blocks = await AppScope.read(context).api.fetchPortal();
      if (!mounted) return;
      final first = blocks.isEmpty ? null : blocks.first;
      setState(() => _notices = first?.items.take(6).toList() ?? const []);
    } catch (_) {
      // 公告失败不影响主列表。
    }
  }

  Future<void> _reload() async {
    final future = _load();
    setState(() => _future = future);
    await future.then<void>((_) {}).catchError((Object _) {});
    _loadNotices();
  }

  void _switchView(GuideView view) {
    if (view == _view) return;
    setState(() {
      _view = view;
      _future = _load();
    });
  }

  void _switchBoard(HomeBoard? board) {
    if (board == _board) return;
    setState(() {
      _board = board;
      _future = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lightBackground,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _reload,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _Header(onSearch: () => _openSearch(context))),
              if (_notices.isNotEmpty)
                SliverToBoxAdapter(child: _NoticeStrip(items: _notices)),
              // 标签栏 + 板块筛选吸顶：滚动时固定，只有下方帖子列表滚动。
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyToolbarDelegate(
                  view: _view,
                  board: _board,
                  onViewChanged: _switchView,
                  onBoardChanged: _switchBoard,
                ),
              ),
              FutureBuilder<ThreadListResult>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.only(top: 80),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: StateView(
                        error: snapshot.error,
                        onRetry: _reload,
                      ),
                    );
                  }
                  final threads = snapshot.data?.threads ?? const <ThreadSummary>[];
                  if (threads.isEmpty) {
                    final board = _board;
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: StateView(
                        isEmpty: true,
                        emptyText: board == null ? '这个分类暂时没有内容' : '${board.label}暂时没有内容',
                      ),
                    );
                  }
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    sliver: SliverList.separated(
                      itemCount: threads.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) => _ThreadCard(thread: threads[index]),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSearch(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SearchPage()),
    );
  }
}

/// 顶部：左侧图标 + 两行标题，右侧两个圆形按钮。
class _Header extends StatelessWidget {
  const _Header({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.brand,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.forum_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '吾爱破解',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    height: 1.15,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  '52pojie.cn 技术社区',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          _RoundButton(icon: Icons.notifications_none_rounded, onTap: () {}),
          const SizedBox(width: 10),
          _RoundButton(icon: Icons.search_rounded, onTap: onSearch),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.lightBorder),
        ),
        child: Icon(icon, size: 20, color: AppColors.textBody),
      ),
    );
  }
}

/// 公告轮播：横向滚动，右侧露出下一张的边缘提示可滑。
class _NoticeStrip extends StatelessWidget {
  const _NoticeStrip({required this.items});

  final List<PortalItem> items;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = items[index];
          return SizedBox(
            width: MediaQuery.of(context).size.width - 64,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.noticeBackground,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.brandSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.campaign_outlined,
                      size: 19,
                      color: AppColors.brandSoftText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          '社区公告',
                          style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 吸顶头部：分类标签（最新 / 回复 / 热门 / 精华）+ 板块筛选。
///
/// 固定在滚动视图顶部（`pinned: true`），背景用页面底色盖住滚上来的卡片。
/// 高度固定 100（标签栏 60 + 板块行 40），内部把字号缩放钳在 1.0，
/// 避免系统字体放大撑破固定高度。
class _StickyToolbarDelegate extends SliverPersistentHeaderDelegate {
  const _StickyToolbarDelegate({
    required this.view,
    required this.board,
    required this.onViewChanged,
    required this.onBoardChanged,
  });

  final GuideView view;
  final HomeBoard? board;
  final ValueChanged<GuideView> onViewChanged;
  final ValueChanged<HomeBoard?> onBoardChanged;

  static const double _height = 100;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.0,
      child: Container(
        height: _height,
        color: AppColors.lightBackground,
        child: Column(
          children: [
            _SegmentBar(current: view, onChanged: onViewChanged),
            _BoardFilterBar(board: board, onChanged: onBoardChanged),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyToolbarDelegate oldDelegate) =>
      oldDelegate.view != view || oldDelegate.board != board;
}

/// 板块筛选：胶囊下拉按钮，选项为「全部板块 / 悬赏问答区 / 精品软件区」。
class _BoardFilterBar extends StatelessWidget {
  const _BoardFilterBar({required this.board, required this.onChanged});

  final HomeBoard? board;
  final ValueChanged<HomeBoard?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = board;
    final active = selected != null;
    return SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
        child: Row(
          children: [
            PopupMenuButton<HomeBoard?>(
              tooltip: '筛选板块',
              initialValue: selected,
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: onChanged,
              itemBuilder: (context) => [
                for (final item in <HomeBoard?>[null, ...HomeBoard.values])
                  PopupMenuItem<HomeBoard?>(
                    value: item,
                    height: 42,
                    child: Row(
                      children: [
                        Icon(
                          item == null ? Icons.apps_rounded : Icons.forum_outlined,
                          size: 18,
                          color: item == selected ? AppColors.brand : AppColors.textMuted,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          item?.label ?? '全部板块',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: item == selected ? FontWeight.w600 : FontWeight.w500,
                            color: item == selected ? AppColors.brand : AppColors.textBody,
                          ),
                        ),
                        const Spacer(),
                        if (item == selected)
                          const Icon(Icons.check_rounded, size: 18, color: AppColors.brand),
                      ],
                    ),
                  ),
              ],
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: active ? AppColors.brandSoft : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: active ? AppColors.brand : AppColors.lightBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.filter_alt_outlined,
                      size: 15,
                      color: active ? AppColors.brand : AppColors.textBody,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      selected?.label ?? '板块筛选',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: active ? AppColors.brand : AppColors.textBody,
                      ),
                    ),
                    const SizedBox(width: 1),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 17,
                      color: active ? AppColors.brand : AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            if (active) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '仅看「${selected.label}」的最新 / 精华',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 分类筛选：白底圆角容器，4 个选项平分。
class _SegmentBar extends StatelessWidget {
  const _SegmentBar({required this.current, required this.onChanged});

  final GuideView current;
  final ValueChanged<GuideView> onChanged;

  static const _items = <(GuideView, IconData)>[
    (GuideView.newThread, Icons.bolt_rounded),
    (GuideView.newReply, Icons.chat_bubble_outline_rounded),
    (GuideView.hot, Icons.local_fire_department_rounded),
    (GuideView.digest, Icons.workspace_premium_rounded),
  ];

  static const _labels = <GuideView, String>{
    GuideView.newThread: '最新',
    GuideView.newReply: '回复',
    GuideView.hot: '热门',
    GuideView.digest: '精华',
  };

  @override
  Widget build(BuildContext context) {
    // 固定高度（= 4 + 6 + 1 + 34 + 1 + 6 + 8 = 60），供吸顶头部计算总高度。
    return Container(
      height: 60,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        children: [
          for (final (view, icon) in _items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(view),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: view == current ? AppColors.pillActive : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: view == current ? Colors.white : AppColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _labels[view]!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: view == current ? FontWeight.w600 : FontWeight.w500,
                          color: view == current ? Colors.white : AppColors.textBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 帖子卡片：用户行 + 标题 + 可选摘要。
class _ThreadCard extends StatelessWidget {
  const _ThreadCard({required this.thread});

  final ThreadSummary thread;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          AppRoutes.thread(thread.tid, title: thread.title),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.lightBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AuthorAvatar(name: thread.author),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          thread.author ?? '匿名',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          thread.createTime ?? thread.lastPostTime ?? '',
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if ((thread.typeName ?? '').isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.brandSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        thread.typeName!,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.brandSoftText,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (thread.isSticky || thread.isDigest) ...[
                    _Badge(
                      text: thread.isDigest ? '精' : '顶',
                      color: thread.isDigest ? AppColors.warning : AppColors.danger,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Expanded(
                    child: Text(
                      thread.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (thread.forumName != null) ...[
                    Flexible(
                      child: Text(
                        thread.forumName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  const Spacer(),
                  _Meta(icon: Icons.remove_red_eye_outlined, text: '${thread.views}'),
                  const SizedBox(width: 12),
                  _Meta(icon: Icons.mode_comment_outlined, text: '${thread.replies}'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.textMuted),
        const SizedBox(width: 3),
        Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
      ],
    );
  }
}
