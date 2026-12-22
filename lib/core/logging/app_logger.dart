import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 日志级别。数字越大越严重，用于设置最小输出级别。
enum LogLevel { debug, info, warn, error }

extension LogLevelX on LogLevel {
  /// 单字母缩写，写进日志文件。
  String get short => switch (this) {
        LogLevel.debug => 'D',
        LogLevel.info => 'I',
        LogLevel.warn => 'W',
        LogLevel.error => 'E',
      };

  String get label => switch (this) {
        LogLevel.debug => '调试',
        LogLevel.info => '信息',
        LogLevel.warn => '警告',
        LogLevel.error => '错误',
      };
}

/// 一条日志。
class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.details,
    this.stack,
  });

  final DateTime time;
  final LogLevel level;

  /// 来源模块：`http` / `parse` / `auth` / `ui` / `app`。
  final String tag;
  final String message;

  /// 附加信息：页面片段、响应头、URL 等。
  final String? details;

  /// 异常堆栈。
  final String? stack;

  bool get isError => level == LogLevel.error;

  /// 单行文本形式，写文件与复制到剪贴板都用它。
  String toLine() {
    final buffer = StringBuffer()
      ..write(formatTimestamp(time))
      ..write(' [')
      ..write(level.short)
      ..write('] [')
      ..write(tag)
      ..write('] ')
      ..write(message);
    if (details != null && details!.isNotEmpty) {
      buffer
        ..write(' | ')
        ..write(details);
    }
    if (stack != null && stack!.isNotEmpty) {
      buffer
        ..write('\n')
        ..write(stack);
    }
    return buffer.toString();
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  /// `2026-12-22 10:11:12.345`。不引 intl，避免为一个时间戳加依赖。
  static String formatTimestamp(DateTime time) {
    final local = time.toLocal();
    return '${local.year}-${_two(local.month)}-${_two(local.day)} '
        '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}.'
        '${local.millisecond.toString().padLeft(3, '0')}';
  }
}

/// 应用日志器。
///
/// 设计目标只有一条：**出问题时能靠它定位，而不是靠猜**。因此：
/// - 内存里保留最近 [maxEntries] 条，UI 能立刻看到，不依赖文件 IO；
/// - 同时落盘，进程被杀之后仍能翻旧账（滚动 [maxFiles] 个文件）；
/// - 自动脱敏：cookie、密码、formhash 一律不落盘，日志可以放心贴给别人看。
///
/// 纯 Dart 实现（不 import Flutter），所以能在 `dart test` 里直接测。
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  final List<LogEntry> _buffer = <LogEntry>[];
  final StreamController<LogEntry> _controller = StreamController<LogEntry>.broadcast();

  LogLevel _minLevel = LogLevel.debug;
  int _maxEntries = 800;

  String? _directory;
  int _maxFileBytes = 1024 * 1024;
  int _maxFiles = 3;
  int _writtenBytes = 0;
  Future<void> _writeChain = Future<void>.value();

  void Function(String line)? _mirror;

  /// 去重：同 tag + 同 message 在 [dedupeWindow] 内只记一条。
  ///
  /// UI 重建（如 StateView 每次 build）会把同一条错误刷屏，
  /// 把真实的新错误挤出窗口，反而丢掉了排查线索。
  static const Duration dedupeWindow = Duration(seconds: 3);
  String? _lastKey;
  DateTime? _lastKeyTime;
  int _suppressed = 0;

  /// 最近日志（旧 → 新）。
  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_buffer);

  /// 实时流，UI 用它做增量刷新。
  Stream<LogEntry> get stream => _controller.stream;

  LogLevel get minLevel => _minLevel;

  /// 当前日志文件目录；为 null 表示只写内存。
  String? get directory => _directory;

  int get errorCount => _buffer.where((entry) => entry.isError).length;

  /// 初始化。
  ///
  /// [directory] 传应用支持目录即可；传 null 则只在内存里保留（测试用）。
  /// [mirror] 一般接 `debugPrint`，方便 `flutter run` 时同时看控制台。
  void configure({
    String? directory,
    int maxEntries = 800,
    int maxFileBytes = 1024 * 1024,
    int maxFiles = 3,
    LogLevel minLevel = LogLevel.debug,
    void Function(String line)? mirror,
  }) {
    _maxEntries = maxEntries;
    _maxFileBytes = maxFileBytes;
    _maxFiles = maxFiles;
    _minLevel = minLevel;
    _mirror = mirror;
    _directory = directory;

    if (directory != null) {
      try {
        final dir = Directory(directory);
        if (!dir.existsSync()) dir.createSync(recursive: true);
        final file = File('${dir.path}/app.log');
        _writtenBytes = file.existsSync() ? file.lengthSync() : 0;
      } catch (_) {
        // 目录建不出来就退化成纯内存日志，不能让日志系统自己把应用搞崩。
        _directory = null;
        _writtenBytes = 0;
      }
    }
  }

  /// 调整最小级别（设置页的「详细日志」开关）。
  void setMinLevel(LogLevel level) {
    _minLevel = level;
  }

  void d(String tag, String message, {String? details}) =>
      log(LogLevel.debug, tag, message, details: details);

  void i(String tag, String message, {String? details}) =>
      log(LogLevel.info, tag, message, details: details);

  void w(String tag, String message, {String? details}) =>
      log(LogLevel.warn, tag, message, details: details);

  void e(String tag, String message, {Object? error, StackTrace? stack, String? details}) {
    final text = error == null ? message : '$message：$error';
    log(LogLevel.error, tag, text, stack: stack, details: details);
  }

  /// 统一入口。
  void log(
    LogLevel level,
    String tag,
    String message, {
    String? details,
    StackTrace? stack,
  }) {
    if (level.index < _minLevel.index) return;

    // 同一条消息短时间内重复出现时只计一次，但要告知被折叠了多少条。
    final key = '$tag|$level|$message|${details ?? ''}';
    final now = DateTime.now();
    final lastTime = _lastKeyTime;
    if (key == _lastKey && lastTime != null && now.difference(lastTime) < dedupeWindow) {
      _lastKeyTime = now;
      _suppressed++;
      return;
    }
    final folded = _suppressed;
    _suppressed = 0;
    _lastKey = key;
    _lastKeyTime = now;

    final entry = LogEntry(
      time: now,
      level: level,
      tag: tag,
      message: redact(message),
      details: details == null
          ? (folded > 0 ? '（此前 ${folded + 1} 条相同日志已折叠）' : null)
          : redact(details),
      stack: stack?.toString(),
    );

    _buffer.add(entry);
    if (_buffer.length > _maxEntries) {
      _buffer.removeRange(0, _buffer.length - _maxEntries);
    }

    if (!_controller.isClosed) _controller.add(entry);
    _mirror?.call(entry.toLine());
    _enqueueWrite(entry);
  }

  /// 把 [html] 压成一段可读片段，用于定位「解析失败时页面到底长什么样」。
  static String snippet(String html, {int max = 400}) {
    if (html.isEmpty) return '<empty>';
    final flat = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (flat.isEmpty) return '<只有标签，无正文>';
    return flat.length <= max ? flat : '${flat.substring(0, max)}…';
  }

  /// 脱敏。日志可能被用户复制粘贴出去，凭据不能跟着走。
  static String redact(String input) {
    var output = input;
    for (final rule in _secretRules) {
      output = output.replaceAllMapped(rule.$1, rule.$2);
    }
    return output;
  }

  static final List<(RegExp, String Function(Match))> _secretRules = [
    (
      RegExp(r'(cookie\s*:\s*)([^\n]*)', caseSensitive: false),
      (m) => '${m.group(1)}<redacted>',
    ),
    (
      RegExp(
        r'\b(password|pwd|passwd|formhash|seccodeverify|seccodehash|answer)\s*=\s*[^&\s,;]*',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}=<redacted>',
    ),
    (
      RegExp(
        r'\b([A-Za-z0-9]{4}_\d{4}_(?:auth|saltkey|salt|lastvisit|lastact))\s*=\s*[^;&\s]*',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}=<redacted>',
    ),
    (
      RegExp(r'(set-cookie\s*:\s*)([^\n]*)', caseSensitive: false),
      (m) => '${m.group(1)}<redacted>',
    ),
  ];

  /// 把全部日志拼成一段文本（含已滚动的历史文件），供导出/复制。
  Future<String> exportAll() async {
    final buffer = StringBuffer();
    final dir = _directory;
    if (dir != null) {
      // 旧文件在前，当前文件在后。
      for (var index = _maxFiles - 1; index >= 1; index--) {
        final file = File('$dir/app.$index.log');
        if (file.existsSync()) {
          try {
            buffer.write(await file.readAsString());
          } catch (_) {}
        }
      }
      final current = File('$dir/app.log');
      if (current.existsSync()) {
        try {
          buffer.write(await current.readAsString());
        } catch (_) {}
      }
    }
    if (buffer.isEmpty) {
      buffer.write(_buffer.map((entry) => entry.toLine()).join('\n'));
    }
    buffer.write('\n--- 导出时间 ${LogEntry.formatTimestamp(DateTime.now())} ---\n');
    return buffer.toString();
  }

  /// 清空内存与文件。
  Future<void> clear() async {
    _buffer.clear();
    _lastKey = null;
    _lastKeyTime = null;
    _suppressed = 0;
    final dir = _directory;
    if (dir == null) return;
    for (var index = 1; index < _maxFiles; index++) {
      final file = File('$dir/app.$index.log');
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    final current = File('$dir/app.log');
    if (current.existsSync()) {
      try {
        await current.delete();
      } catch (_) {}
    }
    _writtenBytes = 0;
  }

  void _enqueueWrite(LogEntry entry) {
    if (_directory == null) return;
    final line = '${entry.toLine()}\n';
    // 串行写，避免并发 append 交错。
    _writeChain = _writeChain.then((_) => _append(line)).catchError((Object _) {});
  }

  Future<void> _append(String line) async {
    final dir = _directory;
    if (dir == null) return;
    try {
      final bytes = utf8.encode(line);
      await File('$dir/app.log').writeAsBytes(bytes, mode: FileMode.append, flush: false);
      _writtenBytes += bytes.length;
      if (_writtenBytes > _maxFileBytes) await _rotate();
    } catch (_) {
      // 写盘失败不影响应用运行。
    }
  }

  Future<void> _rotate() async {
    final dir = _directory;
    if (dir == null) return;
    try {
      final oldest = File('$dir/app.${_maxFiles - 1}.log');
      if (oldest.existsSync()) await oldest.delete();
      for (var index = _maxFiles - 2; index >= 1; index--) {
        final from = File('$dir/app.$index.log');
        if (from.existsSync()) await from.rename('$dir/app.${index + 1}.log');
      }
      final current = File('$dir/app.log');
      if (current.existsSync()) await current.rename('$dir/app.1.log');
      _writtenBytes = 0;
    } catch (_) {}
  }
}

/// 短别名，写日志时不用到处 import 前缀。
// ignore: non_constant_identifier_names
final AppLogger AppLog = AppLogger.instance;
