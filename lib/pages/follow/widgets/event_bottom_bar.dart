import 'package:material_ui/material_ui.dart';

import '../../../components/app_toast.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/feed_event.dart';
import 'feed_action_count.dart';

/// 动态详情底部：「说点什么」输入框占位 + 点赞 / 评论数。
///
/// 三个动作都还是占位（后端 `/comment/new`、`/resource/like` 已就绪，
/// 前端没接），点了给一句提示，别静默无反应。
class EventBottomBar extends StatelessWidget {
  const EventBottomBar({super.key, required this.event});

  final FeedEvent event;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: BoxDecoration(
          color: colors.card,
          border: Border(top: BorderSide(color: colors.divider, width: 0.5)),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: GestureDetector(
                onTap: () => showAppToast(context, '发评论暂未支持'),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: colors.placeholder,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '说点什么...',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.2,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            FeedActionCount(
              asset: event.liked
                  ? AppConstants.feedPraisedIcon
                  : AppConstants.feedPraiseIcon,
              count: event.likedCount,
              color: colors.textPrimary,
              tinted: !event.liked,
              onTap: () => showAppToast(context, '点赞暂未支持'),
            ),
            const SizedBox(width: 16),
            FeedActionCount(
              asset: AppConstants.feedCommentIcon,
              count: event.commentCount,
              color: colors.textPrimary,
              onTap: () => showAppToast(context, '评论暂未支持'),
            ),
          ],
        ),
      ),
    );
  }
}
