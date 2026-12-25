/// 全站数据模型。所有字段都按「页面里能拿到什么」设计，不做臆测填充。
library;

/// 分页信息。
class PageInfo {
  const PageInfo({this.current = 1, this.total = 1});

  final int current;
  final int total;

  bool get hasPrev => current > 1;
  bool get hasNext => current < total;

  static const PageInfo empty = PageInfo();
}

/// 版块分组（如【 软件安全 】）。
class ForumGroup {
  const ForumGroup({required this.gid, required this.name, required this.boards});

  final int gid;
  final String name;
  final List<ForumBoard> boards;
}

/// 单个版块。
class ForumBoard {
  const ForumBoard({
    required this.fid,
    required this.name,
    this.description,
    this.todayCount,
    this.threadCount,
    this.postCount,
    this.lastThreadTitle,
    this.lastPoster,
    this.lastPostTime,
    this.subBoards = const [],
    this.color,
  });

  final int fid;
  final String name;
  final String? description;

  /// 今日新帖数。
  final int? todayCount;
  final int? threadCount;
  final int? postCount;
  final String? lastThreadTitle;
  final String? lastPoster;
  final String? lastPostTime;

  /// 子版块。
  final List<ForumBoard> subBoards;

  /// 版块名在页面里带的颜色（`style="color: #F30012;"`）。
  final String? color;
}

/// 主题列表项。
class ThreadSummary {
  const ThreadSummary({
    required this.tid,
    required this.title,
    this.fid,
    this.forumName,
    this.author,
    this.authorId,
    this.typeName,
    this.createTime,
    this.lastPoster,
    this.lastPostTime,
    this.replies = 0,
    this.views = 0,
    this.isSticky = false,
    this.isDigest = false,
    this.hasAttachment = false,
    this.isClosed = false,
    this.reward,
    this.heat,
  });

  final int tid;
  final String title;
  final int? fid;
  final String? forumName;
  final String? author;
  final int? authorId;

  /// 主题分类，如「原创工具」。
  final String? typeName;
  final String? createTime;
  final String? lastPoster;
  final String? lastPostTime;
  final int replies;
  final int views;
  final bool isSticky;
  final bool isDigest;
  final bool hasAttachment;
  final bool isClosed;

  /// 悬赏金额（`[悬赏 30 CB吾爱币]`）。
  final int? reward;

  /// 热度值（`title="热度: 3472"`）。
  final int? heat;

  String get url => 'https://www.52pojie.cn/thread-$tid-1-1.html';

  /// 只覆盖需要改的字段；其余原样保留。
  ThreadSummary copyWith({bool? isDigest}) => ThreadSummary(
        tid: tid,
        title: title,
        fid: fid,
        forumName: forumName,
        author: author,
        authorId: authorId,
        typeName: typeName,
        createTime: createTime,
        lastPoster: lastPoster,
        lastPostTime: lastPostTime,
        replies: replies,
        views: views,
        isSticky: isSticky,
        isDigest: isDigest ?? this.isDigest,
        hasAttachment: hasAttachment,
        isClosed: isClosed,
        reward: reward,
        heat: heat,
      );
}

/// 主题列表 + 分页。
class ThreadListResult {
  const ThreadListResult({required this.threads, required this.page, this.forumName});

  final List<ThreadSummary> threads;
  final PageInfo page;
  final String? forumName;
}

// ---------------------------------------------------------------------------
// 帖子正文：结构化节点
// ---------------------------------------------------------------------------

/// 帖子正文节点。渲染层按类型分派，不做二次解析。
sealed class PostNode {
  const PostNode();
}

/// 纯文本，可带内联样式。
class TextNode extends PostNode {
  const TextNode(this.text, {this.bold = false, this.italic = false, this.color, this.size});

  final String text;
  final bool bold;
  final bool italic;

  /// 形如 `#FF0000`，来自 `<font color>` 或 `<span style>`。
  final String? color;

  /// Discuz 的 `<font size="1..7">`，映射成相对字号倍率。
  final int? size;
}

/// 图片。优先用 `zoomfile`（原图），其次 `file`，最后 `src`。
class ImageNode extends PostNode {
  const ImageNode({required this.url, this.thumbUrl, this.alt});

  final String url;
  final String? thumbUrl;
  final String? alt;
}

/// 代码块（`<pre>` / `class="blockcode"`）。
class CodeNode extends PostNode {
  const CodeNode(this.code, {this.language});

  final String code;
  final String? language;
}

/// 引用回复。
class QuoteNode extends PostNode {
  const QuoteNode({required this.text, this.author, this.time, this.url});

  final String text;
  final String? author;
  final String? time;
  final String? url;
}

/// 站内/站外链接。
class LinkNode extends PostNode {
  const LinkNode({required this.text, required this.url});

  final String text;
  final String url;
}

/// 附件（非图片，通常是压缩包/文档）。
class AttachmentNode extends PostNode {
  const AttachmentNode({
    required this.name,
    required this.url,
    this.size,
    this.downloadCount,
    this.price,
  });

  final String name;
  final String url;
  final String? size;
  final int? downloadCount;

  /// 售价（吾爱币），`null` 表示免费。
  final int? price;
}

/// 分隔线。
class DividerNode extends PostNode {
  const DividerNode();
}

// ---------------------------------------------------------------------------
// 帖子
// ---------------------------------------------------------------------------

/// 单个楼层。
class Post {
  const Post({
    required this.pid,
    required this.author,
    required this.nodes,
    this.authorId,
    this.avatar,
    this.time,
    this.floor,
    this.isOp = false,
    this.rateCount,
    this.rateText,
    this.online = false,
  });

  final int pid;
  final String author;
  final List<PostNode> nodes;
  final int? authorId;
  final String? avatar;
  final String? time;

  /// 楼层号；`null` 表示页面没给（如「推荐」楼层）。
  final int? floor;
  final bool isOp;

  /// 参与评分人数。
  final int? rateCount;

  /// 评分摘要，如「吾爱币 +387 / 热心值 +380」。
  final String? rateText;
  final bool online;

  /// 纯文本摘要，用于列表预览与搜索高亮。
  String get plainText => nodes
      .map((node) => switch (node) {
            TextNode(:final text) => text,
            CodeNode(:final code) => code,
            QuoteNode(:final text) => text,
            LinkNode(:final text) => text,
            ImageNode() => '[图片]',
            AttachmentNode(:final name) => '[附件] $name',
            DividerNode() => '',
          })
      .join()
      .trim();
}

/// 主题详情。
class ThreadDetail {
  const ThreadDetail({
    required this.tid,
    required this.title,
    required this.posts,
    required this.page,
    this.fid,
    this.forumName,
    this.typeName,
    this.views,
    this.replies,
    this.author,
    this.authorId,
    this.heat,
    this.ratingIndex,
    this.isClosed = false,
  });

  final int tid;
  final String title;
  final List<Post> posts;
  final PageInfo page;
  final int? fid;
  final String? forumName;
  final String? typeName;
  final int? views;
  final int? replies;
  final String? author;
  final int? authorId;

  /// 热度（`title="热度: 3472"`）。
  final int? heat;

  /// 评价指数（`title="评价指数 77"`）。
  final int? ratingIndex;
  final bool isClosed;

  Post? get firstPost => posts.isEmpty ? null : posts.first;
}

// ---------------------------------------------------------------------------
// 门户 / 排行榜
// ---------------------------------------------------------------------------

/// 门户页的一个内容块。
class PortalBlock {
  const PortalBlock({required this.title, required this.items});

  final String title;
  final List<PortalItem> items;
}

class PortalItem {
  const PortalItem({required this.title, this.url, this.tid, this.summary});

  final String title;
  final String? url;
  final int? tid;
  final String? summary;
}

/// 排行榜条目（帖子榜与用户榜共用）。
class RankEntry {
  const RankEntry({
    required this.rank,
    required this.title,
    this.url,
    this.tid,
    this.uid,
    this.forumName,
    this.author,
    this.time,
    this.value,
    this.avatar,
  });

  final int rank;
  final String title;
  final String? url;
  final int? tid;
  final int? uid;
  final String? forumName;
  final String? author;
  final String? time;

  /// 榜单数值（回复数 / 发帖数）。
  final String? value;
  final String? avatar;
}

class RankResult {
  const RankResult({required this.title, required this.entries, this.tabs = const []});

  final String title;
  final List<RankEntry> entries;

  /// 可选视图页签：`[(view, label)]`。
  final List<RankTab> tabs;
}

class RankTab {
  const RankTab({required this.query, required this.label});

  /// 相对查询串，如 `type=thread&view=replies&orderby=thisweek`。
  final String query;
  final String label;
}

// ---------------------------------------------------------------------------
// 账号
// ---------------------------------------------------------------------------

/// 登录表单描述（含是否要验证码）。
class LoginForm {
  const LoginForm({
    required this.action,
    required this.formhash,
    this.needSeccode = false,
    this.seccodeHash,
    this.referer,
  });

  /// 提交地址（可能带 loginhash）。
  final String action;
  final String formhash;
  final bool needSeccode;
  final String? seccodeHash;
  final String? referer;
}

/// 当前登录态。
class SessionInfo {
  const SessionInfo({required this.uid, this.username, this.avatar, this.groupTitle, this.formhash});

  final int uid;
  final String? username;
  final String? avatar;
  final String? groupTitle;
  final String? formhash;

  bool get isLoggedIn => uid > 0;

  static const SessionInfo anonymous = SessionInfo(uid: 0);
}

/// 用户主页摘要。
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    this.avatar,
    this.groupTitle,
    this.posts,
    this.credits,
    this.registrationTime,
    this.lastActive,
    this.location,
    this.extraCredits = const {},
  });

  final int uid;
  final String name;
  final String? avatar;
  final String? groupTitle;
  final int? posts;
  final String? credits;
  final String? registrationTime;
  final String? lastActive;
  final String? location;

  /// 积分项（如「吾爱币」「贡献值」「热心值」），按页面出现顺序保留。
  final Map<String, String> extraCredits;
}

// ---------------------------------------------------------------------------
// 每日签到
// ---------------------------------------------------------------------------

/// 签到结果类型。
enum SignOutcome {
  /// 本次签到成功。
  success,

  /// 今天已经签过。
  alreadySigned,

  /// 登录态失效。
  notLoggedIn,

  /// 站点返回了无法归类的提示。
  failed,
}

/// 每日签到结果（Discuz 任务 `id=2`：申请任务 → 领取奖励）。
class SignResult {
  const SignResult({required this.outcome, required this.message});

  final SignOutcome outcome;

  /// 站点提示文本（原样保留，便于排查）。
  final String message;

  /// 视为「今天已签」：成功或已签过都算。
  bool get ok => outcome == SignOutcome.success || outcome == SignOutcome.alreadySigned;

  bool get alreadySigned => outcome == SignOutcome.alreadySigned;
}
