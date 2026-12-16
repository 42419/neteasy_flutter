import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../components/app_toast.dart';
import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../stores/feed_comment_store.dart';
import '../../../stores/session_store.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_comment.dart';
import 'event_comment_row.dart';

/// 评论区自动翻页：距底部 [threshold] 时触发 [FeedCommentStore.loadMore]，
/// 不需要手动点「加载更多」。
///
/// 只监听通知、`return false` 不拦截，外层的下拉刷新照常收到滚动事件。
/// 首次加载的内容不够撑满视口时（`maxScrollExtent == 0`）也会自动补下一页，
/// 免得没得滚就一直停在半页。
class CommentAutoLoadMore extends StatelessWidget {
  const CommentAutoLoadMore({
    super.key,
    required this.child,
    this.threshold = 200,
  });

  final Widget child;

  /// 离底部多少逻辑像素算「即将触底」
  final double threshold;

  @override
  Widget build(BuildContext context) {
    final FeedCommentStore store = context.read<FeedCommentStore>();
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (ScrollMetricsNotification notification) {
        final ScrollMetrics metrics = notification.metrics;
        if (metrics.axis == Axis.vertical && metrics.maxScrollExtent == 0) {
          unawaited(store.loadMore());
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification notification) {
          final ScrollMetrics metrics = notification.metrics;
          if (metrics.axis == Axis.vertical &&
              metrics.maxScrollExtent > 0 &&
              metrics.pixels >= metrics.maxScrollExtent - threshold) {
            unawaited(store.loadMore());
          }
          return false;
        },
        child: child,
      ),
    );
  }
}

/// 评论区列表：热评在前、最新在后，状态与分页都读 [FeedCommentStore]。
///
/// 动态详情页和「看大图时打开的评论面板」共用这一块；
/// 加载中/失败/空态都收在这里，翻页交给外层 [CommentAutoLoadMore]。
class CommentThreadList extends StatelessWidget {
  const CommentThreadList({super.key, this.onTapComment});

  /// 点评论内容/楼中楼时回调（占位提示也由这里给）
  final ValueChanged<FeedComment>? onTapComment;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedCommentStore store = context.watch<FeedCommentStore>();
    final List<CommentThread> threads = store.threads;

    if (store.loading && threads.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (store.error != null && threads.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Column(
          children: <Widget>[
            Text(store.error!, style: AppTheme.caption(colors)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: store.load,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Text(
                  '重试',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.2,
                    color: colors.linkText,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (threads.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Text(
            '还没有评论',
            style: TextStyle(
              fontSize: 13,
              height: 1.2,
              color: colors.textTertiary,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final CommentThread thread in threads)
          CommentThreadTile(
            thread: thread,
            onLike: () => showAppToast(context, '点赞暂未支持'),
            onReply: () => showAppToast(context, '回复暂未支持'),
            onExpand: () => showAppToast(context, '展开评论暂未支持'),
          ),
        // 接近底部时由外层 CommentAutoLoadMore 自动翻页；这里只显示状态，
        // 正常情况没有可点的「加载更多」按钮
        if (store.loadingMore)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (store.moreError != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Text(
                '加载失败，上滑重试',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// 评论区自带的输入行（动态详情页用）：当前账号头像 + 灰胶囊 + 表情入口。
///
/// 布局：头像是当前登录用户头像；胶囊高 35、圆角全圆、底色 #F6F6F6；
/// 右侧三枚图标依次是表情 / 音乐（带加号）/ 图片，各占 32dp 格。
class CommentInputRow extends StatelessWidget {
  const CommentInputRow({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String avatar = context
        .select<SessionStore, String>(
          (SessionStore s) => s.profile?.avatarUrl ?? '',
        )
        .trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        children: <Widget>[
          ClipOval(
            child: SizedBox(
              width: 36,
              height: 36,
              child: avatar.isEmpty
                  ? ColoredBox(color: colors.placeholder)
                  : CoverImage(url: avatar, logicalWidth: 36),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: GestureDetector(
              onTap: onTap ?? () => showAppToast(context, '发评论暂未支持'),
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 35,
                padding: const EdgeInsets.only(left: 16, right: 12),
                decoration: BoxDecoration(
                  color: colors.fieldFill,
                  borderRadius: BorderRadius.circular(17.5),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '说点什么...',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.2,
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 96,
                      height: 35,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _InputToolIcon(
                            asset: AppConstants.commentEmojiIcon,
                            color: colors.textTertiary,
                          ),
                          _InputToolIcon(
                            asset: AppConstants.commentMusicIcon,
                            color: colors.textTertiary,
                          ),
                          _InputToolIcon(
                            asset: AppConstants.commentImageIcon,
                            color: colors.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 评论区底部固定栏：「说点什么...」胶囊 + 点赞 / 收藏 / 评论。
///
/// 动态详情页三枚都显示（[showCollect] true），
/// 看大图时打开的评论面板只有点赞和评论（控制条更窄，输入框更宽）。
class CommentBottomBar extends StatelessWidget {
  const CommentBottomBar({
    super.key,
    required this.liked,
    required this.likeCount,
    required this.commentCount,
    this.showCollect = true,
    this.collectCount = 0,
    this.onLike,
    this.onCollect,
    this.onComment,
    this.onInput,
  });

  final bool liked;
  final int likeCount;
  final int commentCount;
  final bool showCollect;
  final int collectCount;
  final VoidCallback? onLike;
  final VoidCallback? onCollect;
  final VoidCallback? onComment;
  final VoidCallback? onInput;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Container(
      color: colors.card,
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
          child: Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  onTap: onInput ?? () => showAppToast(context, '发评论暂未支持'),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: colors.fieldFill,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '说点什么...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.2,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              _BarAction(liked: liked, count: likeCount, onTap: onLike),
              if (showCollect) ...<Widget>[
                const SizedBox(width: 16),
                GestureDetector(
                  onTap: onCollect,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SvgPicture.asset(
                        AppConstants.collectStarIcon,
                        width: 22,
                        height: 22,
                        colorFilter: ColorFilter.mode(
                          colors.textPrimary,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        collectCount > 0 ? formatCount(collectCount) : '收藏',
                        style: collectCount > 0
                            ? AppTheme.numeric(
                                TextStyle(
                                  fontSize: 15,
                                  height: 1.2,
                                  color: colors.textPrimary,
                                ),
                              )
                            : TextStyle(
                                fontSize: 14,
                                height: 1.2,
                                color: colors.textPrimary,
                              ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 16),
              GestureDetector(
                onTap: onComment,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SvgPicture.asset(
                      AppConstants.feedCommentIcon,
                      width: 22,
                      height: 22,
                      colorFilter: ColorFilter.mode(
                        colors.textPrimary,
                        BlendMode.srcIn,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      formatCount(commentCount),
                      style: AppTheme.numeric(
                        TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarAction extends StatelessWidget {
  const _BarAction({required this.liked, required this.count, this.onTap});

  final bool liked;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SvgPicture.asset(
            liked ? AppConstants.feedPraisedIcon : AppConstants.feedPraiseIcon,
            width: 22,
            height: 22,
            colorFilter: liked
                ? null
                : ColorFilter.mode(colors.textPrimary, BlendMode.srcIn),
          ),
          const SizedBox(width: 5),
          Text(
            formatCount(count),
            style: AppTheme.numeric(
              TextStyle(fontSize: 15, height: 1.2, color: colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// 输入框右侧一枚工具图标：32dp 格子里居中画 22dp
class _InputToolIcon extends StatelessWidget {
  const _InputToolIcon({required this.asset, required this.color});

  final String asset;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Center(
        child: SvgPicture.asset(
          asset,
          width: 18,
          height: 18,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
      ),
    );
  }
}
