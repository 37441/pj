import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/site_image.dart';
import '../widgets/state_view.dart';

/// 排行榜页：帖子榜（回复/查看/收藏）与用户榜（发帖/在线/积分）。
///
/// 数据来自 `misc.php?mod=ranklist`，游客可见，不需要登录。
class RanklistPage extends StatefulWidget {
  const RanklistPage({super.key});

  @override
  State<RanklistPage> createState() => _RanklistPageState();
}

class _RanklistPageState extends State<RanklistPage> {
  /// 帖子榜与用户榜分组，标签与查询串一一对应。
  static const _groups = <String, List<RankTab>>{
    '主题榜': [
      RankTab(query: 'type=thread&view=replies&orderby=thisweek', label: '本周回复'),
      RankTab(query: 'type=thread&view=views&orderby=thisweek', label: '本周查看'),
      RankTab(query: 'type=thread&view=favorites&orderby=thisweek', label: '本周收藏'),
    ],
    '用户榜': [
      // 站点用户榜只有 view=post（发帖数/精华数/最近30天）与 view=credit（积分/吾爱币/威望），
      // 查询串取自页面页签链接；不存在的 view/orderby 组合会返回「没有相关成员」。
      RankTab(query: 'type=member&view=post&orderby=posts', label: '发帖数'),
      RankTab(query: 'type=member&view=post&orderby=digestposts', label: '精华数'),
      RankTab(query: 'type=member&view=credit&orderby=all', label: '积分'),
      RankTab(query: 'type=member&view=credit&orderby=2', label: '吾爱币'),
      RankTab(query: 'type=member&view=credit&orderby=1', label: '威望'),
    ],
  };

  late String _group = _groups.keys.first;
  late RankTab _tab = _groups[_group]!.first;

  RankResult? _result;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await AppScope.read(context).api.fetchRanklist(query: _tab.query);
      if (!mounted) return;
      setState(() {
        _result = result;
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

  void _selectGroup(String group) {
    if (group == _group) return;
    setState(() {
      _group = group;
      _tab = _groups[group]!.first;
    });
    _load();
  }

  void _selectTab(RankTab tab) {
    if (tab.query == _tab.query) return;
    setState(() => _tab = tab);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _result?.entries ?? const <RankEntry>[];
    final isMemberBoard = _group == '用户榜';

    return Scaffold(
      appBar: AppBar(
        title: const Text('排行榜'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: '刷新',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                for (final group in _groups.keys)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(group),
                      selected: group == _group,
                      onSelected: (_) => _selectGroup(group),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final tab in _groups[_group]!)
                  Padding(
                    padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
                    child: FilterChip(
                      label: Text(tab.label, style: theme.textTheme.bodySmall),
                      selected: tab.query == _tab.query,
                      onSelected: (_) => _selectTab(tab),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: StateView(
                loading: _loading,
                error: _error,
                isEmpty: !_loading && _error == null && entries.isEmpty,
                emptyText: '榜单暂时是空的',
                onRetry: _load,
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 60),
                  itemBuilder: (context, index) => _RankTile(
                    entry: entries[index],
                    isMember: isMemberBoard,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RankTile extends StatelessWidget {
  const _RankTile({required this.entry, required this.isMember});

  final RankEntry entry;
  final bool isMember;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meta = <String>[
      if (entry.author != null && entry.author!.isNotEmpty) entry.author!,
      if (entry.forumName != null && entry.forumName!.isNotEmpty) entry.forumName!,
      if (entry.time != null && entry.time!.isNotEmpty) entry.time!,
    ].join(' · ');

    return InkWell(
      onTap: () {
        final tid = entry.tid;
        if (tid != null && tid > 0) {
          Navigator.of(context).push(AppRoutes.thread(tid, title: entry.title));
          return;
        }
        final uid = entry.uid;
        if (uid != null && uid > 0) {
          Navigator.of(context).push(AppRoutes.user(uid, name: entry.title));
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _RankBadge(rank: entry.rank),
            const SizedBox(width: 10),
            if (isMember) ...[
              UserAvatar(url: entry.avatar, size: 34),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: scheme.onSurface.withAlpha(140),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (entry.value != null && entry.value!.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                entry.value!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (rank) {
      1 => const Color(0xFFE6A23C),
      2 => const Color(0xFF9AA5B1),
      3 => const Color(0xFFC07A46),
      _ => theme.colorScheme.outline,
    };
    final isTop = rank <= 3;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isTop ? color.withAlpha(30) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$rank',
        style: theme.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: isTop ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}
