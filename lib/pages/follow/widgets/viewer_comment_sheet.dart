import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../api/ncm_repository.dart';
import '../../../components/app_toast.dart';
import '../../../components/pull_to_refresh.dart';
import '../../../stores/feed_comment_store.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/feed_event.dart';
import 'comment_section.dart';

/// 「看大图时打开评论区」：半屏圆角面板盖在大图页上，顶上是可拖拽的把手，
/// 底部只有输入 / 点赞 / 评论。
///
/// 和动态详情页的区别：没有顶栏作者、没有评论输入行，
/// 底板是页面底色（#F4F7FA），高度约在工具栏下方（留出上面的关闭按钮）。
class ViewerCommentSheet extends StatelessWidget {
  const ViewerCommentSheet({
    super.key,
    required this.event,
    required this.height,
  });

  final FeedEvent event;

  /// 面板高度（调用方按屏幕高度和顶栏位置算好）
  final double height;

  /// 打开面板。返回的 Future 在面板收起后完成。
  static Future<void> show(BuildContext context, {required FeedEvent event}) {
    final double sheetTop = MediaQuery.paddingOf(context).top + 56 + 8;
    final double sheetHeight = MediaQuery.sizeOf(context).height - sheetTop;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: false,
      elevation: 0,
      backgroundColor: AppTheme.transparent,
      barrierColor: AppTheme.faded(AppTheme.viewerBackground, 0.35),
      barrierLabel: '关闭评论',
      builder: (BuildContext sheetContext) =>
          ChangeNotifierProvider<FeedCommentStore>(
            create: (BuildContext context) => FeedCommentStore(
              context.read<NcmRepository>(),
              threadId: event.threadId,
            )..load(),
            child: ViewerCommentSheet(event: event, height: sheetHeight),
          ),
    );
  }

  /// 面板下拉刷新评论：成功写入缓存，失败保留现有列表并提示
  Future<void> _refresh(BuildContext context) async {
    final FeedCommentStore store = context.read<FeedCommentStore>();
    final bool ok = await store.refresh();
    if (!context.mounted || ok) {
      return;
    }
    showAppToast(context, '评论刷新失败，请稍后重试');
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedCommentStore store = context.watch<FeedCommentStore>();
    final int total = store.total > 0 ? store.total : event.commentCount;
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: ColoredBox(
          color: colors.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '评论 $total',
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Expanded(
                child: PullToRefresh(
                  onRefresh: () => _refresh(context),
                  builder: (BuildContext context, double extraTop) =>
                      CommentAutoLoadMore(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          child: Column(
                            children: <Widget>[
                              SizedBox(height: extraTop),
                              CommentThreadList(
                                onTapComment: (_) =>
                                    showAppToast(context, '查看评论暂未支持'),
                              ),
                            ],
                          ),
                        ),
                      ),
                ),
              ),
              CommentBottomBar(
                showCollect: false,
                liked: event.liked,
                likeCount: event.likedCount,
                commentCount: event.commentCount,
                onLike: () => showAppToast(context, '点赞暂未支持'),
                onComment: () => showAppToast(context, '评论暂未支持'),
                onInput: () => showAppToast(context, '发评论暂未支持'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
