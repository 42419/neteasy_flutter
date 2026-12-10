import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_comment.dart';
import 'feed_action_count.dart';
import 'feed_vip_badge.dart';

/// 动态详情里的一条评论：头像 + 昵称/时间 + 正文 + 右侧点赞数。
///
/// 点赞与「展开 N 条」目前都是占位回调，真实接口（`/comment/like`、
/// `/comment/event` 的楼中楼）还没接。
class EventCommentRow extends StatelessWidget {
  const EventCommentRow({
    super.key,
    required this.comment,
    this.onLike,
    this.onExpand,
  });

  final FeedComment comment;
  final VoidCallback? onLike;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String meta = formatRelativeTime(comment.timeMs);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipOval(
            child: SizedBox(
              width: 32,
              height: 32,
              child: comment.user.avatarUrl.isEmpty
                  ? ColoredBox(color: colors.placeholder)
                  : CoverImage(url: comment.user.avatarUrl, logicalWidth: 32),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        comment.user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.2,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    if (comment.user.vipLevel > 0) ...<Widget>[
                      const SizedBox(width: 5),
                      FeedVipBadge(user: comment.user, height: 14),
                    ],
                    if (meta.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(meta, style: AppTheme.caption(colors)),
                    ],
                  ],
                ),
                if (comment.replyToName.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    '回复 @${comment.replyToName}：${comment.replyToContent}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: colors.textTertiary,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  comment.content,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: colors.textPrimary,
                  ),
                ),
                if (comment.replyCount > 0) ...<Widget>[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onExpand,
                    behavior: HitTestBehavior.opaque,
                    child: Text(
                      '展开${comment.replyCount}条评论',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        color: colors.linkText,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          FeedActionCount(
            asset: comment.liked
                ? AppConstants.feedPraisedIcon
                : AppConstants.feedPraiseIcon,
            count: comment.likedCount,
            color: colors.textSecondary,
            iconSize: 16,
            gap: 4,
            fontSize: 12,
            tinted: !comment.liked,
            onTap: onLike,
          ),
        ],
      ),
    );
  }
}
