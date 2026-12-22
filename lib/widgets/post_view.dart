import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/utils/link_launcher.dart';
import '../core/theme/app_theme.dart';
import '../data/models/models.dart';
import 'site_image.dart';

/// 楼层卡片：左侧作者栏 + 右侧正文。
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, this.onAuthorTap});

  final Post post;
  final VoidCallback? onAuthorTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: AppTheme.cardDecoration(context),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onAuthorTap,
                child: UserAvatar(url: post.avatar, size: 34),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: onAuthorTap,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              post.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: onAuthorTap == null ? null : AppColors.brand,
                              ),
                            ),
                          ),
                          if (post.isOp) ...[
                            const SizedBox(width: 6),
                            _chip('楼主', AppColors.brand),
                          ],
                        ],
                      ),
                      if (post.time != null)
                        Text(
                          post.time!,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor),
                        ),
                    ],
                  ),
                ),
              ),
              if (post.floor != null)
                Text(
                  '${post.floor}#',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                )
              else if (post.rateCount != null && post.rateCount! > 0)
                Text(
                  '${post.rateCount} 人评分',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                ),
            ],
          ),
          if (post.rateText != null && post.rateText!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const Icon(Icons.star_rate_rounded, size: 14, color: AppColors.accent),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      post.rateText!,
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.accent),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 20),
          PostContent(nodes: post.nodes),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color, height: 1.4)),
    );
  }
}

/// 正文渲染：按节点类型分派。
class PostContent extends StatelessWidget {
  const PostContent({super.key, required this.nodes});

  final List<PostNode> nodes;

  @override
  Widget build(BuildContext context) {
    if (nodes.isEmpty) {
      return Text('（无内容）', style: Theme.of(context).textTheme.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final node in nodes)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _buildNode(context, node),
          ),
      ],
    );
  }

  Widget _buildNode(BuildContext context, PostNode node) {
    final theme = Theme.of(context);
    return switch (node) {
      TextNode(:final text, :final bold, :final italic, :final color, :final size) => SelectableText(
          text,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: bold ? FontWeight.w600 : null,
            fontStyle: italic ? FontStyle.italic : null,
            color: _parseColor(color) ?? theme.textTheme.bodyMedium?.color,
            fontSize: size == null ? null : 12.0 + size * 1.4,
            height: 1.55,
          ),
        ),
      ImageNode(:final url, :final thumbUrl) => GestureDetector(
          onTap: () => _openImage(context, url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SiteImage(
              thumbUrl ?? url,
              fit: BoxFit.contain,
              placeholderIcon: Icons.broken_image_outlined,
            ),
          ),
        ),
      CodeNode(:final code, :final language) => _codeBlock(context, code, language),
      QuoteNode(:final text, :final author) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withAlpha(120),
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(color: AppColors.brand.withAlpha(120), width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (author != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '$author 发表于引用',
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.brand),
                  ),
                ),
              Text(text, style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
            ],
          ),
        ),
      LinkNode(:final text, :final url) => InkWell(
          onTap: () => _openUrl(context, url),
          child: Text(
            text.isEmpty ? url : text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.brand,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      AttachmentNode(:final name, :final url, :final size, :final price) => _attachment(
          context,
          name: name,
          url: url,
          size: size,
          price: price,
        ),
      DividerNode() => const Divider(height: 16),
    };
  }

  Widget _codeBlock(BuildContext context, String code, String? language) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? const Color(0xFF15181C)
            : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Text(
              language ?? '代码',
              style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            child: SelectableText(
              code,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _attachment(
    BuildContext context, {
    required String name,
    required String url,
    String? size,
    int? price,
  }) {
    final theme = Theme.of(context);
    final isPaid = price != null && price > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.brand.withAlpha(16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            isPaid ? Icons.shopping_bag_outlined : Icons.attach_file_rounded,
            size: 18,
            color: AppColors.brand,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: theme.textTheme.bodySmall, maxLines: 2),
                Text(
                  [
                    if (size != null) size,
                    if (isPaid) '$price 吾爱币',
                    if (url.isNotEmpty) '点击下载',
                  ].join(' · '),
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.hintColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color? _parseColor(String? hex) {
    if (hex == null) return null;
    var value = hex.replaceAll('#', '').trim();
    if (value.length == 3) {
      value = value.split('').map((c) => '$c$c').join();
    }
    if (value.length != 6) return null;
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return null;
    return Color(0xFF000000 | parsed);
  }

  void _openImage(BuildContext context, String url) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ImageViewer(url: url),
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final absolute = url.startsWith('http') ? url : '${AppConfig.baseUrl}/$url';
    await launchExternal(context, absolute);
  }

  static Future<void> launchExternal(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final opened = await openWithSystem(url);
    if (!opened) {
      messenger?.showSnackBar(SnackBar(content: Text('无法打开链接：$url')));
    }
  }
}

/// 全屏看图（内置 InteractiveViewer，不额外引三方库）。
class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: InteractiveViewer(
        minScale: 0.8,
        maxScale: 5,
        child: Center(child: SiteImage(url, fit: BoxFit.contain)),
      ),
    );
  }
}
