import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/ncm_repository.dart';
import '../../components/app_toast.dart';
import '../../components/viewer_close_button.dart';
import '../../stores/feed_comment_store.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/feed_comment.dart';
import '../../viewmodels/feed_event.dart';
import 'widgets/event_body.dart';
import 'widgets/event_bottom_bar.dart';
import 'widgets/event_comment_row.dart';

/// 动态详情：黑底 + 白色圆角面板，上面是发布者、全文、配图，下面是评论。
///
/// 两种入口共用同一页：点「查看全文」从顶部看起，
/// 点评论按钮进来自动滚到评论区（[openAtComments]）。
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

  final ScrollController _scroll = ScrollController();
  final GlobalKey _commentsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.openAtComments) {
      // 评论区标题第一帧就在（内容是加载中），不必等数据回来
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToComments());
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToComments() {
    final BuildContext? target = _commentsKey.currentContext;
    if (!mounted || target == null) {
      return;
    }
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Scaffold(
      backgroundColor: AppTheme.viewerBackground,
      body: Column(
        children: <Widget>[
          SafeArea(
            bottom: false,
            child: SizedBox(
              height: _barHeight,
              child: Row(
                children: <Widget>[
                  const SizedBox(width: 4),
                  ViewerCloseButton(onTap: () => Navigator.of(context).pop()),
                ],
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
              child: ColoredBox(
                color: colors.card,
                child: Column(
                  children: <Widget>[
                    Expanded(child: _buildScroll(context, colors)),
                    EventBottomBar(event: widget.event),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScroll(BuildContext context, AppColors colors) {
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          EventBody(event: widget.event),
          const SizedBox(height: 14),
          Divider(height: 0.5, thickness: 0.5, color: colors.divider),
          _buildComments(context, colors),
          SizedBox(height: MediaQuery.paddingOf(context).bottom + 12),
        ],
      ),
    );
  }

  Widget _buildComments(BuildContext context, AppColors colors) {
    final FeedCommentStore store = context.watch<FeedCommentStore>();
    // 接口没给 total（或有旧值时）退回动态本身的评论数
    final int total = store.total > 0 ? store.total : widget.event.commentCount;
    return Column(
      key: _commentsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            '评论 $total',
            style: TextStyle(
              fontSize: 15,
              height: 1.2,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (store.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (store.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: <Widget>[
                Text(store.error!, style: AppTheme.caption(colors)),
                const SizedBox(height: 8),
                TextButton(onPressed: store.load, child: const Text('重试')),
              ],
            ),
          )
        else if (store.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text('还没有评论', style: AppTheme.caption(colors)),
            ),
          )
        else
          for (final FeedComment comment in store.comments)
            EventCommentRow(
              comment: comment,
              onLike: () => showAppToast(context, '点赞暂未支持'),
              onExpand: () => showAppToast(context, '展开评论暂未支持'),
            ),
        if (!store.loading && (store.hasMore || store.moreError != null))
          _buildMoreRow(colors, store),
      ],
    );
  }

  /// 「加载更多」：失败后原地重试，不把已有列表换成错误页
  Widget _buildMoreRow(AppColors colors, FeedCommentStore store) {
    if (store.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: GestureDetector(
          onTap: store.loadMore,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              store.moreError == null ? '加载更多' : '加载失败，点这里重试',
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                color: colors.linkText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
