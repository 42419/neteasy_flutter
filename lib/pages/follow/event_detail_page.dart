import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/ncm_repository.dart';
import '../../components/app_toast.dart';
import '../../components/cover_image.dart';
import '../../components/pull_to_refresh.dart';
import '../../constants/app_constants.dart';
import '../../stores/feed_comment_store.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/feed_event.dart';
import 'widgets/comment_section.dart';
import 'widgets/event_body.dart';
import 'widgets/feed_vip_badge.dart';

/// 动态详情（整页白底）：顶栏作者 → 图文正文 → 评论标题 + 输入行 + 评论列表
/// → 底部固定条（输入 / 点赞 / 收藏 / 评论）。
///
/// 两个入口共用同一页：点动态空白/标题/正文从顶部看起；
/// 点评论按钮进来时自动滚到评论区（[openAtComments]）。
///
/// 评论走 `/comment/event?threadId=`，`threadId` 取 `info.threadId`，
/// 不是动态 id。数据与分页在 [FeedCommentStore]，这里只管编排。
class EventDetailPage extends StatelessWidget {
  const EventDetailPage({
    super.key,
    required this.event,
    this.openAtComments = false,
  });

  final FeedEvent event;

  /// 打开后是否直接滚到评论区
  final bool openAtComments;

  @override
  Widget build(BuildContext context) {
    // 评论属于这一页，用局部 Provider：退出即释放，不占全局
    return ChangeNotifierProvider<FeedCommentStore>(
      create: (BuildContext context) => FeedCommentStore(
        context.read<NcmRepository>(),
        threadId: event.threadId,
      )..load(),
      child: _EventDetailView(event: event, openAtComments: openAtComments),
    );
  }
}

class _EventDetailView extends StatefulWidget {
  const _EventDetailView({required this.event, required this.openAtComments});

  final FeedEvent event;
  final bool openAtComments;

  @override
  State<_EventDetailView> createState() => _EventDetailViewState();
}

class _EventDetailViewState extends State<_EventDetailView> {
  /// 顶栏高度（不含状态栏）
  static const double _barHeight = 56;

  /// 评论跳转的滚动时长与曲线，和页面路由的进出场保持同一节奏
  static const Duration _commentScrollDuration = Duration(milliseconds: 320);
  static const Curve _commentScrollCurve = Curves.easeOutCubic;

  final ScrollController _scroll = ScrollController();
  final GlobalKey _commentsKey = GlobalKey();

  /// 评论首屏还没回来时先记下跳转意图：加载中页面可能还不够高，
  /// 这时 ensureVisible 会被 maxScrollExtent 卡住，等加载完又没有第二次机会。
  bool _waitingForComments = false;

  @override
  void initState() {
    super.initState();
    _waitingForComments = widget.openAtComments;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 点击评论按钮 / 进入评论区时调用；评论还在加载就先等首屏结果。
  void _requestCommentsScroll() {
    if (!mounted) {
      return;
    }
    if (context.read<FeedCommentStore>().loading) {
      _waitingForComments = true;
      return;
    }
    _scrollToComments();
  }

  void _scrollToComments() {
    final BuildContext? target = _commentsKey.currentContext;
    if (!mounted || target == null) {
      return;
    }
    // 从正文平滑滚到评论区顶部，不再瞬间跳过去
    Scrollable.ensureVisible(
      target,
      alignment: 0.0,
      duration: _commentScrollDuration,
      curve: _commentScrollCurve,
    );
  }

  /// 下拉刷新评论：强制绕过缓存；失败保留现有列表并提示
  Future<void> _refreshComments() async {
    final FeedCommentStore store = context.read<FeedCommentStore>();
    final bool ok = await store.refresh();
    if (!mounted || ok) {
      return;
    }
    showAppToast(context, '评论刷新失败，请稍后重试');
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedEvent event = widget.event;
    final FeedCommentStore store = context.watch<FeedCommentStore>();
    if (_waitingForComments && !store.loading) {
      _waitingForComments = false;
      // 等这一帧的评论列表排完版，拿到真实的滚动范围再滚
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToComments());
    }
    // 接口没给 total 或有旧值时退回动态本身的评论数
    final int total = store.total > 0 ? store.total : event.commentCount;
    return Scaffold(
      backgroundColor: colors.card,
      body: Column(
        children: <Widget>[
          ColoredBox(
            color: colors.card,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: _barHeight,
                child: _DetailTopBar(event: event),
              ),
            ),
          ),
          Expanded(
            child: PullToRefresh(
              onRefresh: _refreshComments,
              builder: (BuildContext context, double extraTop) =>
                  CommentAutoLoadMore(
                    child: CustomScrollView(
                      controller: _scroll,
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      slivers: <Widget>[
                        SliverToBoxAdapter(child: SizedBox(height: extraTop)),
                        SliverToBoxAdapter(child: EventBody(event: event)),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Container(
                              height: 0.5,
                              color: colors.divider,
                            ),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Padding(
                                key: _commentsKey,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  6,
                                ),
                                child: Text(
                                  '评论 $total',
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.2,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                              CommentInputRow(),
                            ],
                          ),
                        ),
                        ...buildCommentSlivers(context, store),
                      ],
                    ),
                  ),
            ),
          ),
          CommentBottomBar(
            liked: event.liked,
            likeCount: event.likedCount,
            commentCount: event.commentCount,
            onLike: () => showAppToast(context, '点赞暂未支持'),
            onCollect: () => showAppToast(context, '收藏暂未支持'),
            onComment: _requestCommentsScroll,
          ),
        ],
      ),
    );
  }
}

/// 详情页顶栏：返回 → 作者头像/昵称/等级徽章 → 更多
class _DetailTopBar extends StatelessWidget {
  const _DetailTopBar({required this.event});

  final FeedEvent event;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedUser user = event.user;
    return Row(
      children: <Widget>[
        GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: SvgPicture.asset(
              AppConstants.playlistBackIcon,
              width: 11,
              height: 18,
              colorFilter: ColorFilter.mode(
                colors.textPrimary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () => showAppToast(context, '个人主页暂未支持'),
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: <Widget>[
              ClipOval(
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: user.avatarUrl.isEmpty
                      ? ColoredBox(color: colors.placeholder)
                      : CoverImage(url: user.avatarUrl, logicalWidth: 32),
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.2,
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
                FeedVipBadge(user: user),
              ],
            ],
          ),
        ),
        const Spacer(),
        GestureDetector(
          onTap: () => showAppToast(context, '更多操作暂未支持'),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: SvgPicture.asset(
              AppConstants.moreIcon,
              width: 11,
              height: 18,
              colorFilter: ColorFilter.mode(
                colors.textPrimary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
