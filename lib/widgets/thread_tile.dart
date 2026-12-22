import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../data/models/models.dart';

/// 主题列表里的一行。版块页、导读页、搜索结果共用。
class ThreadTile extends StatelessWidget {
  const ThreadTile({
    super.key,
    required this.thread,
    this.onTap,
    this.showForum = false,
  });

  final ThreadSummary thread;
  final VoidCallback? onTap;

  /// 导读/搜索这类跨版块列表需要显示版块名。
  final bool showForum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final metaStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withAlpha(150),
      fontSize: 12,
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: RichText(
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      children: [
                        if (thread.isSticky) _tag('置顶', AppColors.danger),
                        if (thread.isDigest) _tag('精华', AppColors.success),
                        if (thread.hasAttachment) _tag('附件', AppColors.brand),
                        if (thread.typeName != null && thread.typeName!.isNotEmpty)
                          _tag(thread.typeName!, AppColors.brand),
                        TextSpan(
                          text: thread.title,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 15,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _CountBadge(replies: thread.replies, views: thread.views),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (showForum && thread.forumName != null) ...[
                  Flexible(
                    child: Text(
                      thread.forumName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: metaStyle?.copyWith(color: scheme.primary),
                    ),
                  ),
                  Text(' · ', style: metaStyle),
                ],
                Flexible(
                  child: Text(
                    thread.author ?? '匿名',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: metaStyle,
                  ),
                ),
                if (thread.createTime != null) ...[
                  Text(' · ', style: metaStyle),
                  Text(thread.createTime!, style: metaStyle),
                ],
                const Spacer(),
                if (thread.lastPostTime != null)
                  Text(
                    '最后回复 ${thread.lastPostTime}',
                    style: metaStyle,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static TextSpan _tag(String text, Color color) {
    return TextSpan(
      text: '[$text] ',
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.replies, required this.views});

  final int replies;
  final int views;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 11,
          height: 1.4,
          color: Theme.of(context).colorScheme.onSurface.withAlpha(140),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('$replies 回复', style: style),
        Text('$views 查看', style: style),
      ],
    );
  }
}
