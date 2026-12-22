import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/config/app_config.dart';

/// 带 Referer 的网络图片。
///
/// `attach.52pojie.cn` 校验 Referer，缺了就是 403，所以不能直接用
/// `Image.network`。头像来自 `avatar.52pojie.cn`，同样走这里。
class SiteImage extends StatelessWidget {
  const SiteImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholderIcon = Icons.image_outlined,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData placeholderIcon;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(8);
    final child = CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: fit,
      httpHeaders: const {
        'Referer': AppConfig.imageReferer,
        'User-Agent': AppConfig.userAgent,
      },
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (context, _) => _Placeholder(
        width: width,
        height: height,
        icon: placeholderIcon,
      ),
      errorWidget: (context, _, __) => _Placeholder(
        width: width,
        height: height,
        icon: Icons.broken_image_outlined,
      ),
    );
    return ClipRRect(borderRadius: radius, child: child);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.width, this.height, required this.icon});

  final double? width;
  final double? height;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest.withAlpha(90),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: scheme.outline),
    );
  }
}

/// 圆形头像。`uid` 为空或加载失败时回落到站点默认头像。
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.url, this.size = 36});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final target = (url == null || url!.isEmpty) ? AppConfig.noAvatar : url!;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: target,
        width: size,
        height: size,
        fit: BoxFit.cover,
        httpHeaders: const {
          'Referer': AppConfig.imageReferer,
          'User-Agent': AppConfig.userAgent,
        },
        placeholder: (context, _) => _AvatarFallback(size: size),
        errorWidget: (context, _, __) => _AvatarFallback(size: size),
      ),
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.person, size: size * 0.6, color: scheme.outline),
    );
  }
}
