# 吾爱破解 客户端（pj52）

吾爱破解论坛 `https://www.52pojie.cn/` 的第三方 Flutter 客户端。参考 MT 论坛客户端的
架构分层与信息密度，按 52pojie 的 Discuz! X + GBK 实际情况重写抓取与解析层。

## 快速开始

```bash
flutter pub get
flutter analyze      # 必须零告警
flutter test         # 解析器单测
flutter build apk --release
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

仓库已带 GitHub Actions（`.github/workflows/build.yml`）：推送到 `main` 会自动跑
analyze + test + 构建 APK，产物在 Actions 的 artifact 里下载。

## 站点事实（决定了实现方式）

这些都是抓真实页面验证过的，不是猜的：

| 事实 | 后果 |
|---|---|
| 全站 GBK 编码，`<meta charset="gbk">` | Dio 不能自动解码，必须先取字节再自行解码 |
| `attach.52pojie.cn` 校验 Referer，缺失返回 403 | 所有图片请求手工带 `Referer` + 桌面 UA |
| 游客可用 `forum.php`、`forum-{fid}-{page}.html`、`thread-{tid}-{page}.html`、`portal.php`、`mod=guide`、`misc.php?mod=ranklist` | 首页/版块/帖子/导读/排行全部免登录可用 |
| `search.php` 对游客 302 到 bing 或 503 | 搜索设计为登录后可用，未登录时给出明确提示 |
| `home.php?mod=spacecp` 返回「提示信息」页 | 个人中心不抓，改用 space 页摘要 |
| space 页会触发 WAF（玄武盾）JS 挑战 | HTTP 层识别挑战页并翻译成可读错误，不让解析器吃 JS |
| 登录表单验证码由 JS 注入，首次 POST 会报「验证码填写错误」 | 登录流程必须支持验证码图片 + 二次提交 |

## 架构

```
lib/
├── main.dart                     应用壳：主题、AppScope、底部导航
├── core/
│   ├── config/app_config.dart    站点常量、UA、Referer、超时
│   ├── network/
│   │   ├── forum_http_client.dart  取字节 → GBK 解码 → 识别 WAF/提示页
│   │   ├── cookie_manager.dart     Cookie 持久化（cookie_jar + 文件）
│   │   └── api_exception.dart      错误分类：网络/提示页/WAF/未登录/5xx/解析
│   ├── theme/app_theme.dart      蓝色主色 + 橙色强调，亮暗两套
│   ├── logging/
│   │   ├── app_logger.dart        日志核心：分级、脱敏、去重、落盘、导出
│   │   ├── error_reporter.dart     接管 FlutterError 与未捕获异步异常
│   │   └── log_summary.dart        设置页用的条数摘要
│   ├── utils/                    GBK 文本、HTML 工具、URL 工具、外链打开
│   └── app_routes.dart           路由集中定义
├── data/
│   ├── models/models.dart        全部数据模型（纯 Dart，可脱离 Flutter 测试）
│   ├── parsers/                  6 个解析器，逐个用真实页面 fixture 覆盖
│   └── api/forum_api.dart        接口封装，返回模型或抛 ApiException
├── services/
│   ├── app_state.dart            全局状态（InheritedNotifier，无第三方状态库）
│   └── settings_service.dart     SharedPreferences 设置
├── widgets/                      ThreadTile、PostView、SiteImage、StateView
└── pages/                        首页/版块/版块列表/帖子/搜索/排行/用户/登录/我的/设置/日志
```

设计取舍：

- **不用 provider/riverpod**：状态很浅（会话 + 设置），`InheritedNotifier` 够用，少一个依赖。
- **解析器纯 Dart**：不 import Flutter，所以能脱离 `flutter_test` 用 `dart test` 跑，
  测试循环快。
- **错误先分类再上抛**：UI 拿到的永远是 `ApiException`，能直接决定是「重试」还是「去登录」。

## 日志

排查问题时看 **我的 → 运行日志**（或 设置 → 排查 → 运行日志）。

日志分五级，颜色区分：

| 级别 | 用途 |
|---|---|
| D 调试 | 每个请求的 URL、状态码、耗时、响应大小 |
| I 信息 | 启动、登录成功/失败、日志级别切换 |
| W 警告 | 429、403、WAF 挑战页、站点提示页（需登录）、登录态刷新失败 |
| E 错误 | 网络请求失败、服务端 5xx、解析为空、GBK 解码失败、UI 错误、未捕获异常 |

覆盖范围：

- **HTTP**（`http`）：每个请求的地址/状态/耗时/字节数；Dio 异常类型与堆栈；
  429/403/5xx/WAF 挑战页/站点提示页分类记录。
- **解码**（`decode`）：GBK 解码失败时记录 URL、content-type、字节数。
- **解析**（`parse`）：解析为空时记下 **页面正文片段** —— 判断“站点改版还是登录失效”
  靠的就是这段，没有它只能猜。
- **登录**（`auth`）：登录表单是否需要验证码、失败原因、登录态刷新失败。
- **UI**（`ui`）：`FlutterError.onError` 接管 + 界面错误提示。
- **异步**（`async`）：未捕获的异步异常。

几个特性：

- **脱敏**：Cookie、Set-Cookie、password、formhash、seccodeverify、
  Discuz 的 `xxxx_时间戳_auth/saltkey` 一律替换为 `<redacted>`，日志可以放心贴给别人看。
- **去重**：同 tag+消息 3 秒内只记一条，避免 UI 重建把同一条错误刷满窗口。
- **落盘**：写到应用支持目录的 `logs/app.log`，单文件 1 MB 后滚动，最多 3 个。
  进程被杀后仍能翻旧账。
- **不上传**：日志只在本地，导出靠「复制全部」按钮手动拷。

日常使用只记 I 及以上；需要看每个请求时再到 设置 → 排查 打开「详细日志」。

## 测试

`test/fixtures/` 里是从站点抓下来的真实页面（GBK 原始字节），`test/parsers_test.dart`
覆盖 30 个用例，`test/logger_test.dart` 覆盖 16 个用例（脱敏、去重、上限、页面片段、落盘）：

- GBK 解码（含畸形字节容错）
- 首页版块索引、版块主题列表（置顶/普通）、导读页
- 帖子详情（楼层、正文节点结构、统计、分页）
- 门户页、排行榜（帖子榜 + 用户榜）
- 账号（登录表单字段、游客识别、验证码失败识别、302 成功）

## 已知限制

- 发帖/回复/评分未实现（需要 formhash + 验证码，且发帖接口对 UA 敏感）。
- 搜索需登录，游客会看到提示。
- 签名、评分详情、附件购买等次要字段未解析。
- Release 用 debug 签名（仓库不放私钥）。要正式签名请自行加 `android/key.properties`
  并在 `android/app/build.gradle.kts` 里替换 `signingConfig`。

## 免责

非官方客户端，与吾爱破解论坛无关联。内容版权归论坛及原作者所有。
