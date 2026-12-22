import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// 列表里的作者头像。
///
/// 导读/列表接口不返回头像地址，若每次都去猜 URL 会发大量无效请求，
/// 所以这里用首字母 + 稳定配色，视觉上也能区分不同作者。
class AuthorAvatar extends StatelessWidget {
  const AuthorAvatar({super.key, required this.name, this.size = 36});

  final String? name;
  final double size;

  static const _palette = <Color>[
    Color(0xFF516E97),
    Color(0xFF6B8CAE),
    Color(0xFF7C9A92),
    Color(0xFF9A8CAE),
    Color(0xFFAE8C7C),
    Color(0xFF8C9AAE),
  ];

  @override
  Widget build(BuildContext context) {
    final label = _initial(name);
    final color = _colorFor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        shape: BoxShape.circle,
        border: Border.all(color: color.withAlpha(70)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w600,
          color: color,
          height: 1,
        ),
      ),
    );
  }

  static String _initial(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.characters.first.toUpperCase();
  }

  static Color _colorFor(String? name) {
    final trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return AppColors.brand;
    final hash = trimmed.codeUnits.fold<int>(0, (sum, unit) => sum + unit);
    return _palette[hash % _palette.length];
  }
}
