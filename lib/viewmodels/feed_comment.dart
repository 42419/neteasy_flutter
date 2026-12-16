/// 动态的评论。
///
/// 网易云的评论结构各端一致：`user` / `content` / `time` / `likedCount` /
/// `beReplied`。这里只取详情页要展示的字段，楼层回复只留第一层预览。
library;

import 'feed_event.dart';

/// 一条评论。
class FeedComment {
  const FeedComment({
    required this.id,
    required this.user,
    required this.content,
    this.timeMs = 0,
    this.timeText = '',
    this.location = '',
    this.liked = false,
    this.likedCount = 0,
    this.replyToName = '',
    this.replyToContent = '',
    this.replyCount = 0,
    this.parentId = 0,
  });

  final int id;
  final FeedUser user;
  final String content;
  final int timeMs;

  /// 服务端给的相对时间（`昨天13:05` / `11分钟前`）。
  ///
  /// 页面直接用这个；缺省时再用 [timeMs] 自己算。
  final String timeText;

  /// 发布地（`ipLocation.location`），空串表示接口没给
  final String location;

  final bool liked;
  final int likedCount;

  /// 楼中楼：被回复人的昵称与他那句话（`beReplied[0]`）
  final String replyToName;
  final String replyToContent;

  /// 楼中楼的条数（`showReplyCount` / `replyCount`），0 表示接口没给
  final int replyCount;

  /// 所属主评论 id（`parentCommentId`）；0 表示这是一级评论
  final int parentId;
}

/// 一条主评论 + 它已经拿到的楼中楼回复（按返回顺序）。
class CommentThread {
  const CommentThread({
    required this.root,
    this.replies = const <FeedComment>[],
  });

  final FeedComment root;
  final List<FeedComment> replies;
}

/// 一页评论。
class FeedCommentPage {
  const FeedCommentPage({
    this.total = 0,
    this.hotComments = const <FeedComment>[],
    this.comments = const <FeedComment>[],
    this.more = false,
  });

  /// 评论总数（页面标题「评论 N」用它）
  final int total;

  /// 热门评论（先展示这一组，按接口顺序）
  final List<FeedComment> hotComments;

  /// 最新评论（首页 + 加载更多追加）
  final List<FeedComment> comments;

  final bool more;
}
