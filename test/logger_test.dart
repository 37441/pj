import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pj52/core/logging/app_logger.dart';

/// 日志器是排查问题的最后一道防线，它自己出错就没人能查了。
/// 因此这里只测「会不会泄密」「会不会刷屏」「能不能落盘」三件事。
void main() {
  group('脱敏', () {
    test('Cookie 头不落盘', () {
      final out = AppLogger.redact(
        'Cookie: cdb_auth=abc123; cdb_saltkey=xyz789; _ga=GA1.2.3',
      );
      expect(out, contains('<redacted>'));
      expect(out, isNot(contains('abc123')));
      expect(out, isNot(contains('xyz789')));
      expect(out, isNot(contains('GA1.2.3')));
    });

    test('Set-Cookie 响应头不落盘', () {
      final out = AppLogger.redact('set-cookie: cdb_auth=deadbeef; path=/');
      expect(out, isNot(contains('deadbeef')));
    });

    test('表单字段脱敏', () {
      final out = AppLogger.redact(
        'username=alice&password=hunter2&formhash=8f3a2b&seccodeverify=AB12',
      );
      expect(out, contains('username=alice')); // 用户名保留，便于排查
      expect(out, isNot(contains('hunter2')));
      expect(out, isNot(contains('8f3a2b')));
      expect(out, isNot(contains('AB12')));
    });

    test('Discuz 认证 cookie 脱敏（4 位_时间戳_后缀 形式）', () {
      final out = AppLogger.redact('cdb1_2132_auth=abcdefgh; cdb1_2132_saltkey=wxyz');
      expect(out, isNot(contains('abcdefgh')));
      expect(out, isNot(contains('wxyz')));
    });

    test('普通 URL 不被误伤', () {
      const url = 'https://www.52pojie.cn/thread-12345-1-1.html';
      expect(AppLogger.redact(url), url);
    });
  });

  group('日志记录', () {
    setUp(() {
      AppLog.configure(directory: null);
      AppLog.setMinLevel(LogLevel.debug);
    });

    test('按级别过滤', () {
      AppLog.configure(directory: null, minLevel: LogLevel.warn);
      final before = AppLog.entries.length;
      AppLog.d('t', '调试不该出现');
      AppLog.i('t', '信息也不该出现');
      expect(AppLog.entries.length, before);

      AppLog.w('t', '警告应该出现');
      expect(AppLog.entries.length, before + 1);
    });

    test('error 方法把异常文本带进消息', () {
      AppLog.e('t', '请求失败', error: StateError('boom'));
      final last = AppLog.entries.last;
      expect(last.message, contains('请求失败'));
      expect(last.message, contains('boom'));
      expect(last.isError, isTrue);
    });

    test('短时间内的重复日志被折叠，不刷屏', () {
      AppLog.clear();
      final before = AppLog.entries.length;
      for (var i = 0; i < 20; i++) {
        AppLog.e('ui', '界面错误：需要登录后才能查看');
      }
      // 只应留下 1 条，而不是 20 条。
      expect(AppLog.entries.length - before, 1);
    });

    test('不同消息不会被折叠', () {
      AppLog.clear();
      final before = AppLog.entries.length;
      AppLog.e('ui', '错误 A');
      AppLog.e('ui', '错误 B');
      expect(AppLog.entries.length - before, 2);
    });

    test('超出上限时丢弃最旧的条目', () {
      AppLog.configure(directory: null, maxEntries: 5);
      for (var i = 0; i < 12; i++) {
        AppLog.i('t', '第 $i 条');
      }
      expect(AppLog.entries.length, 5);
      expect(AppLog.entries.last.message, '第 11 条');
    });
  });

  group('页面片段', () {
    test('剥掉标签与脚本，只留正文', () {
      const html = '''
<html><head><style>.a{color:red}</style><script>var x=1;</script></head>
<body><div class="alert">需要登录</div><p>请先登录</p></body></html>''';
      final snippet = AppLogger.snippet(html);
      expect(snippet, contains('需要登录'));
      expect(snippet, isNot(contains('var x=1')));
      expect(snippet, isNot(contains('color:red')));
      expect(snippet, isNot(contains('<')));
    });

    test('超长内容被截断', () {
      final snippet = AppLogger.snippet('啊' * 1000, max: 50);
      expect(snippet.length, lessThanOrEqualTo(51));
      expect(snippet, endsWith('…'));
    });

    test('空内容给出明确标记', () {
      expect(AppLogger.snippet(''), '<empty>');
      expect(AppLogger.snippet('<div></div>'), '<只有标签，无正文>');
    });
  });

  group('落盘', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pj52_log_test');
      AppLog.configure(directory: dir.path, minLevel: LogLevel.debug);
    });

    tearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('日志写入文件并可导出', () async {
      AppLog.e('http', 'GET 失败（连接超时）', details: 'https://www.52pojie.cn/forum.php');
      // 写盘是串行的异步链，等它落完。
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final file = File('${dir.path}/app.log');
      expect(file.existsSync(), isTrue);

      final exported = await AppLog.exportAll();
      expect(exported, contains('GET 失败'));
      expect(exported, contains('forum.php'));
      expect(exported, contains('导出时间'));
    });

    test('文件里的内容同样经过脱敏', () async {
      AppLog.i('http', 'Cookie: cdb_auth=supersecret', details: 'password=secret123');
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final content = File('${dir.path}/app.log').readAsStringSync();
      expect(content, isNot(contains('supersecret')));
      expect(content, isNot(contains('secret123')));
    });

    test('清空后文件被删除', () async {
      AppLog.i('t', '待清空');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await AppLog.clear();
      expect(AppLog.entries, isEmpty);
      expect(File('${dir.path}/app.log').existsSync(), isFalse);
    });
  });
}
