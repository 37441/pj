import 'dart:convert';
import 'dart:typed_data';

import 'package:charset/charset.dart';

/// GBK / UTF-8 自适应解码。
///
/// 52pojie.cn 全站输出 `charset=gbk`，但附件接口、部分 AJAX 响应是 UTF-8，
/// 因此不能无脑 `utf8.decode`。策略：
/// 1. 先看 HTTP 头里的 charset（调用方传进来）；
/// 2. 再看 HTML `<meta charset>`；
/// 3. 都没有就尝试严格 UTF-8，失败回落 GBK。
abstract final class GbkText {
  static const String _utf8Name = 'utf-8';

  static const List<String> _gbkAliases = ['gbk', 'gb2312', 'gb18030', 'cp936'];

  /// 把原始字节解码成 Dart 字符串。
  static String decode(List<int> bytes, {String? contentType}) {
    if (bytes.isEmpty) return '';

    final fromHeader = _charsetFromContentType(contentType);
    if (fromHeader != null) return _decodeAs(bytes, fromHeader);

    final sniffed = _sniffMetaCharset(bytes);
    if (sniffed != null) return _decodeAs(bytes, sniffed);

    return _decodeAs(bytes, _utf8Name);
  }

  static String _decodeAs(List<int> bytes, String charset) {
    final name = charset.toLowerCase();
    if (_gbkAliases.contains(name)) {
      return gbk.decode(bytes, allowMalformed: true);
    }
    // UTF-8 优先严格解码，失败后按 GBK 兜底（站点混排时常见）。
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      return gbk.decode(bytes, allowMalformed: true);
    }
  }

  /// 从 `text/html; charset=gbk` 里取出 charset。
  static String? _charsetFromContentType(String? contentType) {
    if (contentType == null || contentType.isEmpty) return null;
    final match = RegExp(r'charset\s*=\s*"?([\w\-]+)"?', caseSensitive: false)
        .firstMatch(contentType);
    return match?.group(1);
  }

  /// 在 HTML 头部 4KB 里嗅探 `<meta charset>`。
  ///
  /// 只保留 ASCII 可见字符再匹配，避免 GBK 双字节里的 0x3C 之类造成误判。
  static String? _sniffMetaCharset(List<int> bytes) {
    final head = bytes.length > 4096 ? bytes.sublist(0, 4096) : bytes;
    final probe = String.fromCharCodes(
      head.map((b) => (b >= 0x20 && b < 0x7F) ? b : 0x20),
    );
    final direct = RegExp(r'''<meta[^>]+charset\s*=\s*["']?([\w\-]+)''', caseSensitive: false)
        .firstMatch(probe);
    return direct?.group(1);
  }

  /// 把字符串按 GBK 编码成字节，用于构造表单 / 查询串。
  static Uint8List encodeGbk(String text) => Uint8List.fromList(gbk.encode(text));

  /// 按 GBK 做 URL 百分号编码（Discuz 的搜索词、用户名都用站点编码）。
  ///
  /// `Uri.encodeQueryComponent` 只能处理 UTF-8，所以这里自己拼。
  static String encodeQueryComponent(String text) {
    final buffer = StringBuffer();
    for (final byte in gbk.encode(text)) {
      final b = byte & 0xFF;
      if (_isUnreserved(b)) {
        buffer.writeCharCode(b);
      } else if (b == 0x20) {
        buffer.write('+');
      } else {
        buffer.write('%');
        buffer.write(b.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return buffer.toString();
  }

  static bool _isUnreserved(int b) {
    const digits = 0x30, nine = 0x39;
    const upperA = 0x41, upperZ = 0x5A;
    const lowerA = 0x61, lowerZ = 0x7A;
    return (b >= digits && b <= nine) ||
        (b >= upperA && b <= upperZ) ||
        (b >= lowerA && b <= lowerZ) ||
        b == 0x2D ||
        b == 0x5F ||
        b == 0x2E ||
        b == 0x7E;
  }
}
