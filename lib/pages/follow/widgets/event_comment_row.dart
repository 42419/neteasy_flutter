import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_comment.dart';
import '../../../viewmodels/feed_event.dart';
import 'feed_vip_badge.dart';

/// 评论区的一层楼：主评论 + 楼中楼预览 +「展开 N 条评论」。
///
/// 尺寸（浅色底）：主头像 40、正文左边界 63dp；回复缩进到头像对齐
/// 正文左边界，回复头像 24、正文 14sp。右侧点赞是「数字在左、拇指在右」，
/// 0 赞时显示「赞」。
class CommentThreadTile extends StatelessWidget {
  const CommentThreadTile({
    super.key,
    required this.thread,
    this.onLike,
    this.onReply,
    this.onExpand,
  });

  final CommentThread thread;
  final VoidCallback? onLike;
  final VoidCallback? onReply;
  final VoidCallback? onExpand;

  /// 预览最多展示几条楼中楼
  static const int _previewReplies = 2;

  @override
  Widget build(BuildContext context) {
    final FeedComment root = thread.root;
    final List<FeedComment> replies = thread.replies;
    final int replyTotal = root.replyCount > replies.length
        ? root.replyCount
        : replies.length;
    final List<FeedComment> preview = replies.take(_previewReplies).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _CommentAvatar(url: root.user.avatarUrl, size: 36),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _NameLine(user: root.user, fontSize: 14)),
                    const SizedBox(width: 8),
                    _CommentLike(
                      liked: root.liked,
                      count: root.likedCount,
                      fontSize: 12,
                      onTap: onLike,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  root.content,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppTheme.colorsOf(context).textPrimary,
                  ),
                ),
                // 楼主的时间/地点/回复紧跟在楼主正文下面，不跟着整组评论
                // （含楼中楼）一起沉到底部
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Text(
                      _metaOf(root),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: AppTheme.colorsOf(context).textTertiary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: onReply,
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        '回复',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: AppTheme.colorsOf(context).textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (preview.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 13),
                    child: Column(
                      children: <Widget>[
                        for (final FeedComment reply in preview)
                          _ReplyRow(reply: reply, onReply: onReply),
                      ],
                    ),
                  ),
                if (replyTotal > 0)
                  GestureDetector(
                    onTap: onExpand,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SizedBox(width: 31),
                          Text(
                            '展开$replyTotal条评论',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.3,
                              color: AppTheme.colorsOf(context).linkText,
                            ),
                          ),
                          const SizedBox(width: 3),
                          _ChevronDown(
                            color: AppTheme.colorsOf(context).linkText,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _metaOf(FeedComment comment) {
    final String time = comment.timeText.isNotEmpty
        ? comment.timeText
        : formatRelativeTime(comment.timeMs);
    return <String>[
      time,
      comment.location,
    ].where((String part) => part.isNotEmpty).join(' · ');
  }
}

/// 楼中楼预览的一行：头像 24、昵称 13、正文 14
class _ReplyRow extends StatelessWidget {
  const _ReplyRow({required this.reply, this.onReply});

  final FeedComment reply;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String meta = CommentThreadTile._metaOf(reply);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _CommentAvatar(url: reply.user.avatarUrl, size: 24),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _NameLine(user: reply.user, fontSize: 13)),
                    const SizedBox(width: 8),
                    _CommentLike(
                      liked: reply.liked,
                      count: reply.likedCount,
                      fontSize: 12,
                      small: true,
                      onTap: onReply,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  reply.content,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: <Widget>[
                    Text(
                      meta,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: colors.textTertiary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: onReply,
                      behavior: HitTestBehavior.opaque,
                      child: Text(
                        '回复',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 昵称 + SVIP/VIP 徽章。SVIP 金色，VIP 与普通用户用主文字色。
class _NameLine extends StatelessWidget {
  const _NameLine({required this.user, required this.fontSize});

  final FeedUser user;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(
          child: Text(
            user.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.25,
              color: AppTheme.userNameColor(
                svip: user.svip,
                colors: colors,
                normal: colors.textPrimary,
              ),
            ),
          ),
        ),
        if (user.vipLevel > 0) ...<Widget>[
          const SizedBox(width: 5),
          FeedVipBadge(user: user, height: fontSize >= 15 ? 16 : 14),
        ],
      ],
    );
  }
}

/// 右侧点赞：数量（或「赞」）+ 拇指图标
class _CommentLike extends StatelessWidget {
  const _CommentLike({
    required this.liked,
    required this.count,
    required this.fontSize,
    this.small = false,
    this.onTap,
  });

  final bool liked;
  final int count;
  final double fontSize;
  final bool small;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final TextStyle style = TextStyle(
      fontSize: fontSize,
      height: 1.2,
      color: colors.textSecondary,
    );
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              count > 0 ? formatCount(count) : '赞',
              style: count > 0 ? AppTheme.numeric(style) : style,
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: small ? 18 : 20,
              height: small ? 18 : 20,
              child: SvgPicture.asset(
                liked
                    ? AppConstants.feedPraisedIcon
                    : AppConstants.feedPraiseIcon,
                fit: BoxFit.contain,
                colorFilter: liked
                    ? null
                    : ColorFilter.mode(colors.textSecondary, BlendMode.srcIn),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 展开指示：细线向下箭头（资源包里没有对应的单色矢量，直接画折线）
class _ChevronDown extends StatelessWidget {
  const _ChevronDown({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: CustomPaint(painter: _ChevronPainter(color)),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path path = Path()
      ..moveTo(1, 2.5)
      ..lineTo(size.width / 2, size.height - 2.5)
      ..lineTo(size.width - 1, 2.5);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) => oldDelegate.color != color;
}

class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({required this.url, required this.size});

  final String url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: url.isEmpty
            ? ColoredBox(color: colors.placeholder)
            : CoverImage(url: url, logicalWidth: size),
      ),
    );
  }
}
