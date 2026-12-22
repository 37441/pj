import 'package:flutter/material.dart';

import '../core/app_routes.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import '../widgets/state_view.dart';

/// 版块页：首页 forum.php 的版块分组索引。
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
    return Scaffold(
      appBar: AppBar(title: const Text('版块')),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<ForumGroup>>(
          future: _future,
          builder: (context, snapshot) {
            final groups = snapshot.data;
            return StateView(
              loading: snapshot.connectionState == ConnectionState.waiting,
              error: snapshot.hasError ? snapshot.error : null,
              isEmpty: groups != null && groups.isEmpty,
              onRetry: _reload,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: groups?.length ?? 0,
                itemBuilder: (context, index) => _GroupCard(group: groups![index]),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final ForumGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Container(
        decoration: AppTheme.cardDecoration(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Row(
                children: [
                  Container(width: 3, height: 15, color: AppColors.brand),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.name,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < group.boards.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
              _BoardRow(board: group.boards[i]),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({required this.board});

  final ForumBoard board;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface.withAlpha(140));
    return InkWell(
      onTap: () => Navigator.of(context).push(AppRoutes.board(board.fid, board.name)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    board.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: _parseColor(board.color),
                    ),
                  ),
                ),
                if (board.todayCount != null && board.todayCount! > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withAlpha(26),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '今日 ${board.todayCount}',
                      style: const TextStyle(fontSize: 11, color: AppColors.accent),
                    ),
                  ),
              ],
            ),
            if (board.description != null && board.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                board.description!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ],
            if (board.lastThreadTitle != null && board.lastThreadTitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '最新: ', style: muted),
                    TextSpan(
                      text: board.lastThreadTitle,
                      style: muted?.copyWith(color: scheme.primary),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (board.subBoards.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: board.subBoards
                      .map(
                        (sub) => ActionChip(
                          label: Text(sub.name, style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          onPressed: () =>
                              Navigator.of(context).push(AppRoutes.board(sub.fid, sub.name)),
                        ),
                      )
                      .toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static Color? _parseColor(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    var hex = raw.replaceAll('#', '').trim();
    if (hex.length == 3) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length != 6) return null;
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
  }
}
