import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/config/app_config.dart';
import '../core/network/cookie_manager.dart';

/// 图片加载。
///
/// 站点的图片有两道门槛，缺一样都拿不到：
/// 1. `attach.52pojie.cn` 校验 **Referer**，缺了直接 403；
/// 2. **验证码图**（`misc.php?mod=seccode`）绑在会话上，必须带 **Cookie**，
///    否则服务端给的是另一个会话的图，用户照着填必然「验证码填写错误」。
///
/// `cached_network_image` 只能带静态 header，拿不到运行时的 Cookie，
/// 所以这里自己下载字节：走同一个 [CookieManager] 与桌面 UA，
/// 再把字节交给 `Image.memory`。缓存按 URL 存在内存里，行为可控。
class SiteImage extends StatefulWidget {
  const SiteImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholderIcon = Icons.image_outlined,
    this.referer,
    this.forceRefresh = false,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData placeholderIcon;

  /// 覆盖默认 Referer。验证码图要当成从登录页发出的请求。
  final String? referer;

  /// 跳过内存缓存重新下载（换一张验证码时用）。
  final bool forceRefresh;

  @override
  State<SiteImage> createState() => _SiteImageState();
}

class _SiteImageState extends State<SiteImage> {
  static final Map<String, Uint8List> _cache = <String, Uint8List>{};
  static const int _cacheLimit = 80;

  Uint8List? _bytes;
  bool _failed = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SiteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || widget.forceRefresh != oldWidget.forceRefresh) {
      _failed = false;
      if (widget.forceRefresh) _cache.remove(widget.url);
      _bytes = widget.forceRefresh ? null : _cache[widget.url];
      if (_bytes == null) _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    final cached = _cache[widget.url];
    if (cached != null) {
      setState(() => _bytes = cached);
      return;
    }
    _loading = true;
    try {
      final bytes = await ImageLoader.fetch(widget.url, referer: widget.referer);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _failed = true);
        return;
      }
      if (_cache.length >= _cacheLimit) _cache.clear();
      _cache[widget.url] = bytes;
      setState(() {
        _bytes = bytes;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.circular(8);
    final bytes = _bytes;
    final Widget child;
    if (bytes != null) {
      child = Image.memory(
        bytes,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => _Placeholder(
          width: widget.width,
          height: widget.height,
          icon: Icons.broken_image_outlined,
        ),
      );
    } else if (_failed) {
      child = _Placeholder(
        width: widget.width,
        height: widget.height,
        icon: Icons.broken_image_outlined,
      );
    } else {
      child = _Placeholder(
        width: widget.width,
        height: widget.height,
        icon: widget.placeholderIcon,
      );
    }
    return ClipRRect(borderRadius: radius, child: child);
  }
}

/// 图片字节下载。走与页面请求同一个 Cookie 容器，Referer 可覆盖。
abstract final class ImageLoader {
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      responseType: ResponseType.bytes,
      followRedirects: true,
      validateStatus: (_) => true,
    ),
  );

  static Future<Uint8List?> fetch(String url, {String? referer}) async {
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return null;

    final cookie = await _cookiesFor(uri);
    final response = await _dio.get<List<int>>(
      url,
      options: Options(
        headers: <String, dynamic>{
          'User-Agent': AppConfig.userAgent,
          'Referer': referer ?? AppConfig.imageReferer,
          'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
          if (cookie.isNotEmpty) 'Cookie': cookie,
        },
      ),
    );
    final data = response.data;
    if (data == null || data.isEmpty) return null;
    return Uint8List.fromList(data);
  }

  /// 从持久化 Cookie 里挑出属于该域名的部分。
  static Future<String> _cookiesFor(Uri uri) async {
    try {
      final manager = CookieManager.shared;
      if (manager == null) return '';
      return await manager.headerFor(uri);
    } catch (_) {
      return '';
    }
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

/// 圆形头像。`url` 为空或加载失败时回落到站点默认头像。
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, this.url, this.size = 36});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final target = (url == null || url!.isEmpty) ? AppConfig.noAvatar : url!;
    return ClipOval(
      child: SiteImage(
        target,
        width: size,
        height: size,
        fit: BoxFit.cover,
        borderRadius: BorderRadius.zero,
        placeholderIcon: Icons.person,
      ),
    );
  }
}
