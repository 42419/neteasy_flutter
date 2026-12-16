import 'package:material_ui/material_ui.dart';

import '../../../routes/app_nav.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/feed_pic_urls.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_event.dart';
import 'expandable_text.dart';
import 'feed_action_row.dart';
import 'feed_avatar.dart';
import 'feed_image.dart';
import 'feed_share_card.dart';
import 'feed_vip_badge.dart';

/// 关注流里的一条动态。
///
/// 结构：40dp 圆头像，右侧依次是昵称、时间、标题/正文、配图/分享卡、
/// 动作条；正文左边界和昵称对齐（不是和头像对齐）。
///
/// 点整条动态的空白、标题或正文都进动态详情；
/// 图片与分享卡有自己的点击目标，动作条按钮各自处理。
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

  /// 点空白区域 / 标题 / 正文 /「查看全文」进动态详情
  final VoidCallback? onOpenDetail;
  final VoidCallback? onPlaylist;
  final VoidCallback? onSong;

  /// 多图网格的间距 1dp
  static const double _gridGap = 1;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final TextStyle bodyStyle = TextStyle(
      fontSize: 16,
      height: 1.5,
      color: colors.textPrimary,
    );
    final TextStyle linkStyle = TextStyle(
      fontSize: 14,
      height: 1.5,
      color: colors.linkText,
    );

    return GestureDetector(
      onTap: onOpenDetail,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.pagePadding,
          20,
          AppTheme.pagePadding,
          0,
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
                            height: 1.3,
                            color: AppTheme.userNameColor(
                              svip: event.user.svip,
                              colors: colors,
                              normal: colors.textPrimary,
                            ),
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
                  const SizedBox(height: 3),
                  Text(
                    formatFeedTime(event.timeMs),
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
                        fontSize: 16,
                        height: 1.4,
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
                      title: '歌单: ${event.playlist!.name}',
                      subtitle: event.user.displayName.isEmpty
                          ? ''
                          : 'by ${event.user.displayName}',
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
                  const SizedBox(height: 5),
                  // 动作条点击区总高 54dp，图标在中间
                  SizedBox(
                    height: 54,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FeedActionRow(
                        shareCount: event.shareCount,
                        commentCount: event.commentCount,
                        likedCount: event.likedCount,
                        liked: event.liked,
                        onForward: onForward,
                        onComment: onComment,
                        onPraise: onPraise,
                        onMore: onMore,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 点图打开大图页（透明路由，下滑关闭时能透出列表）
  Widget _openable(
    BuildContext context, {
    required int index,
    required Widget thumb,
  }) {
    return Hero(
      tag: FeedPicUrls.heroTag(event.id, index),
      child: GestureDetector(
        onTap: () =>
            AppNav.openImageViewer(context, event: event, initialIndex: index),
        child: thumb,
      ),
    );
  }

  /// 多图网格外圈才带 8dp 圆角：贴着图片间隙的内角保持直角
  BorderRadius _gridRadius(int index, int count, int columns) {
    final int rows = (count / columns).ceil();
    final int row = index ~/ columns;
    final int col = index % columns;
    final int lastCol = row == rows - 1 ? (count - 1) % columns : columns - 1;
    const Radius r = Radius.circular(AppTheme.radiusCard);
    return BorderRadius.only(
      topLeft: row == 0 && col == 0 ? r : Radius.zero,
      topRight: row == 0 && col == lastCol ? r : Radius.zero,
      bottomLeft: row == rows - 1 && col == 0 ? r : Radius.zero,
      bottomRight: row == rows - 1 && col == lastCol ? r : Radius.zero,
    );
  }

  /// 单图按原比例装进正文栏（高不超过 300dp）；
  /// 多图按网格规则：2 张两列、4 张两列，其余三列，方图 1dp 间距。
  Widget _buildPics(BuildContext context) {
    if (event.pics.length == 1) {
      return _openable(
        context,
        index: 0,
        thumb: FeedImage(pic: event.pics.first),
      );
    }
    final int count = event.pics.length;
    final int columns = count == 2 || count == 4 ? 2 : 3;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double side =
            (constraints.maxWidth - _gridGap * (columns - 1)) / columns;
        return Wrap(
          spacing: _gridGap,
          runSpacing: _gridGap,
          children: <Widget>[
            for (final (int index, FeedPic pic) in event.pics.take(9).indexed)
              _openable(
                context,
                index: index,
                thumb: FeedPicImage(
                  pic: pic,
                  width: side,
                  height: side,
                  borderRadius: _gridRadius(
                    index,
                    event.pics.take(9).length,
                    columns,
                  ),
                  memCacheWidth: 600,
                ),
              ),
          ],
        );
      },
    );
  }
}
