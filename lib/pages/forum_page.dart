import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/state_view.dart';

/// 版块页：首页 forum.php 的版块分组索引。
///
/// 布局按参考图：分组标题（竖条 + 组名 + 数量）+ 双列卡片
/// （圆形彩色图标 + 版块名 + 「今日 N / 进入版块」副标题）。
class ForumPage extends StatefulWidget {
  const ForumPage({super.key});

  @override
  State<ForumPage> createState() => _ForumPageState();
}

class _ForumPageState extends State<ForumPage> {
  late Future<List<ForumGroup>> _future;

  @override
  void initState() {
    super.initState();
    _future = AppScope.read(context).api.fetchForumIndex();
  }

  Future<void> _reload() async {
    final future = AppScope.read(context).api.fetchForumIndex();
    setState(() => _future = future);
    await future.then<void>((_) {}).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '版块',
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _reload(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<ForumGroup>>(
          future: _future,
          builder: (context, snapshot) {
            final groups = snapshot.data;
            final sections = _sectionize(groups ?? const <ForumGroup>[]);
            return StateView(
              loading: snapshot.connectionState == ConnectionState.waiting,
              error: snapshot.hasError ? snapshot.error : null,
              isEmpty: groups != null && groups.isEmpty,
              onRetry: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 28),
                itemCount: sections.length,
                itemBuilder: (context, index) => _GroupSection(group: sections[index]),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 分组规范化：分区名拿不到或所有分区同名时，不强行分组，
/// 直接把全部版块平铺成一个无标题分组（避免满屏「软件安全」）。
List<ForumGroup> _sectionize(List<ForumGroup> groups) {
  if (groups.isEmpty) return groups;
  final names = groups.map((g) => g.name.trim()).toSet();
  if (names.length > 1) return groups;
  return <ForumGroup>[
    ForumGroup(
      gid: 0,
      name: '',
      boards: <ForumBoard>[for (final g in groups) ...g.boards],
    ),
  ];
}

/// 一个分组：组标题 + 双列版块卡片。
class _GroupSection extends StatelessWidget {
  const _GroupSection({required this.group});

  final ForumGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant.withAlpha(150);
    final boards = group.boards;
    final title = group.name.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 17,
                  decoration: BoxDecoration(
                    color: AppColors.brand,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    title,
                    maxLines: 2,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${boards.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          )
        else
          const SizedBox(height: 8),
        if (boards.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 88,
              ),
              itemCount: boards.length,
              itemBuilder: (context, i) => _BoardCard(board: boards[i]),
            ),
          ),
      ],
    );
  }
}

/// 单个版块卡片。
class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.board});

  final ForumBoard board;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final style = _BoardStyle.of(board.name);
    final today = board.todayCount ?? 0;
    final radius = BorderRadius.circular(14);

    return Material(
      color: scheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(AppRoutes.board(board.fid, board.name)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: isDark ? AppPalette.hairlineDark : AppPalette.hairline,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: style.color, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Icon(style.icon, size: 22, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      board.name,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      today > 0 ? '今日 $today' : '进入版块',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        fontWeight: today > 0 ? FontWeight.w600 : FontWeight.w400,
                        color: today > 0
                            ? scheme.primary
                            : scheme.onSurfaceVariant.withAlpha(150),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 版块卡片的图标与底色：按版块名关键字匹配，底色按名称哈希取。
class _BoardStyle {
  const _BoardStyle(this.icon, this.color);

  final IconData icon;
  final Color color;

  static const List<Color> _palette = <Color>[
    Color(0xFF2FA8A0), // 青
    Color(0xFFF2A93B), // 琥珀
    Color(0xFFE85C6B), // 玫红
    Color(0xFF3F8FD6), // 蓝
    Color(0xFFEF7A3D), // 橙
    Color(0xFF8B6BD9), // 紫
    Color(0xFF4FB36A), // 绿
  ];

  /// 关键字 → 图标，顺序即优先级（先匹配先用）。
  static const Map<String, IconData> _iconRules = <String, IconData>{
    '公告': Icons.campaign_rounded,
    '官方': Icons.campaign_rounded,
    '悬赏': Icons.emoji_events_rounded,
    '求助': Icons.emoji_events_rounded,
    '问答': Icons.emoji_events_rounded,
    '逆向': Icons.bug_report_rounded,
    '破解': Icons.bug_report_rounded,
    '安全': Icons.bug_report_rounded,
    '编程': Icons.code_rounded,
    '开发': Icons.code_rounded,
    '源码': Icons.code_rounded,
    '玩机': Icons.smartphone_rounded,
    '手机': Icons.smartphone_rounded,
    '安卓': Icons.smartphone_rounded,
    '软件': Icons.extension_rounded,
    '工具': Icons.extension_rounded,
    '插件': Icons.extension_rounded,
    '交易': Icons.storefront_rounded,
    '商城': Icons.storefront_rounded,
    '游戏': Icons.sports_esports_rounded,
    '影视': Icons.movie_rounded,
    '视频': Icons.movie_rounded,
    '音乐': Icons.library_music_rounded,
    '教程': Icons.menu_book_rounded,
    '资料': Icons.menu_book_rounded,
    '电子书': Icons.menu_book_rounded,
    '站务': Icons.gavel_rounded,
    '管理': Icons.gavel_rounded,
    '举报': Icons.gavel_rounded,
    '申诉': Icons.gavel_rounded,
    '建议': Icons.feedback_rounded,
    '反馈': Icons.feedback_rounded,
    '综合': Icons.forum_rounded,
    '交流': Icons.forum_rounded,
    '灌水': Icons.local_drink_rounded,
  };

  static _BoardStyle of(String name) {
    IconData icon = Icons.forum_rounded;
    for (final entry in _iconRules.entries) {
      if (name.contains(entry.key)) {
        icon = entry.value;
        break;
      }
    }
    final color = _palette[name.hashCode.abs() % _palette.length];
    return _BoardStyle(icon, color);
  }
}
