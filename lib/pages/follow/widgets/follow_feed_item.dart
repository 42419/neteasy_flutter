import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_thumb.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_event.dart';
import '../image_viewer_page.dart';
import 'expandable_text.dart';
import 'feed_action_row.dart';
import 'feed_avatar.dart';
import 'feed_image.dart';
import 'feed_share_card.dart';
import 'feed_vip_badge.dart';

/// 关注流里的一条动态。
///
/// 结构取自真机截图：40dp 圆头像，右侧依次是昵称、时间、正文、配图/分享卡、
/// 动作条；正文左边界和昵称对齐（不是和头像对齐），所以整块右边的内容
/// 都塞在头像右边那个 Expanded 里。
class FollowFeedItem extends StatelessWidget {
  const FollowFeedItem({
    super.key,
    required this.event,
    this.onForward,
    this.onComment,
    this.onPraise,
    this.onMore,
    this.onOpenDetail,
    this.onPlaylist,
    this.onSong,
  });

  final FeedEvent event;

  final VoidCallback? onForward;
  final VoidCallback? onComment;
  final VoidCallback? onPraise;
  final VoidCallback? onMore;

  /// 点「查看全文」/ 正文打开动态详情
  final VoidCallback? onOpenDetail;
  final VoidCallback? onPlaylist;
  final VoidCallback? onSong;

  /// 多图时每张的边长
  static const double _gridGap = 4;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final TextStyle bodyStyle = TextStyle(
      fontSize: 15,
      height: 1.5,
      color: colors.textPrimary,
    );
    final TextStyle linkStyle = TextStyle(
      fontSize: 15,
      height: 1.5,
      color: colors.linkText,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.pagePadding,
        14,
        AppTheme.pagePadding,
        // 动作条到分隔线：真机量得 22dp
        22,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FeedAvatar(url: event.user.avatarUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        event.user.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    // 黑胶等级徽章（「SVIP·柒」）。名字太长时先截名字，
                    // 徽章不许被挤掉，所以放在 Flexible 外面
                    if (event.user.vipLevel > 0) ...<Widget>[
                      const SizedBox(width: 6),
                      FeedVipBadge(user: event.user),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  formatMonthDay(event.timeMs),
                  style: AppTheme.tabularNumbers(
                    TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                if (event.title.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    event.title,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
                if (event.text.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  ExpandableText(
                    text: event.text,
                    style: bodyStyle,
                    linkStyle: linkStyle,
                    onTap: onOpenDetail,
                  ),
                ],
                if (event.pics.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  _buildPics(context),
                ],
                if (event.playlist != null) ...<Widget>[
                  const SizedBox(height: 10),
                  FeedShareCard(
                    coverUrl: event.playlist!.coverUrl,
                    title: event.playlist!.name,
                    subtitle: event.playlist!.trackCount > 0
                        ? '歌单 · ${event.playlist!.trackCount}首'
                        : '歌单',
                    onTap: onPlaylist,
                  ),
                ],
                if (event.song != null) ...<Widget>[
                  const SizedBox(height: 10),
                  FeedShareCard(
                    coverUrl: event.song!.coverUrl,
                    title: event.song!.name,
                    subtitle: event.song!.artist,
                    onTap: onSong,
                  ),
                ],
                const SizedBox(height: 22),
                FeedActionRow(
                  shareCount: event.shareCount,
                  commentCount: event.commentCount,
                  likedCount: event.likedCount,
                  liked: event.liked,
                  onForward: onForward,
                  onComment: onComment,
                  onPraise: onPraise,
                  onMore: onMore,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 点图打开大图页：用官方 `animations` 包的 OpenContainer 做容器变换
  /// （图从列表里的位置长成整页），比自己拼 Hero + 路由过渡稳
  Widget _openable({required int index, required Widget thumb}) {
    return OpenContainer(
      // 关闭态透出列表底色，打开态是纯黑，中间那段也走黑，避免闪白
      closedColor: AppTheme.transparent,
      closedElevation: 0,
      closedShape: const RoundedRectangleBorder(),
      openColor: AppTheme.viewerBackground,
      middleColor: AppTheme.viewerBackground,
      openBuilder: (BuildContext context, VoidCallback _) =>
          ImageViewerPage(event: event, initialIndex: index),
      closedBuilder: (BuildContext context, VoidCallback open) =>
          GestureDetector(onTap: open, child: thumb),
    );
  }

  /// 一张图按原始宽高比竖着排；多张图排成三列方图
  Widget _buildPics(BuildContext context) {
    if (event.pics.length == 1) {
      // 单图按原比例落到正文栏里（高不超过 240）：
      // 不塞固定框、不 cover，所以既不会切边也不会留灰边
      return _openable(index: 0, thumb: FeedImage(pic: event.pics.first));
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double side = (constraints.maxWidth - _gridGap * 2) / 3;
        return Wrap(
          spacing: _gridGap,
          runSpacing: _gridGap,
          children: <Widget>[
            for (final (int index, FeedPic pic) in event.pics.take(9).indexed)
              _openable(
                index: index,
                thumb: CoverThumb(url: pic.url, size: side, crop: false),
              ),
          ],
        );
      },
    );
  }
}
