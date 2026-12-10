import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';

/// 转发 / 评论 / 点赞 + 行尾更多
///
/// 真机量得：三个图标左缘分不要在 68 / 153 / 238dp，间隔正好 85dp，
/// 数字紧跟在图标右侧 6dp 处。所以不是「图标之间留固定间隙」，
/// 而是**三列等宽、各自靠左**——数字变长时下一列也不会被推走。
class FeedActionRow extends StatelessWidget {
  const FeedActionRow({
    super.key,
    required this.shareCount,
    required this.commentCount,
    required this.likedCount,
    required this.liked,
    this.onForward,
    this.onComment,
    this.onPraise,
    this.onMore,
  });

  /// 一列的宽度
  static const double _slot = 85;

  /// 图标占位：三个图标都按 16dp 的可见大小画，占位统一 16，
  /// 后面数字的起点才会齐平
  static const double _iconBox = 16;

  /// 图标与数字之间
  static const double _iconGap = 6;

  /// 三个资源的留白比例不同（viewBox 16 / 24 / 24，墨迹分别占 100% / 77% / 79%），
  /// 都按 16dp 画会出现「分享偏大、评论和点赞偏小」。
  /// 按各自的墨迹占比折算绘制尺寸，可见部分就都是 16dp。
  static const double _forwardSize = 16;
  static const double _commentSize = 21;
  static const double _praiseSize = 20;
  static const double _praisedSize = 16;

  final int shareCount;
  final int commentCount;
  final int likedCount;
  final bool liked;
  final VoidCallback? onForward;
  final VoidCallback? onComment;
  final VoidCallback? onPraise;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Row(
      children: <Widget>[
        SizedBox(
          width: _slot,
          child: _Action(
            asset: AppConstants.feedForwardIcon,
            size: _forwardSize,
            count: shareCount,
            color: colors.textSecondary,
            onTap: onForward,
          ),
        ),
        SizedBox(
          width: _slot,
          child: _Action(
            asset: AppConstants.feedCommentIcon,
            size: _commentSize,
            count: commentCount,
            color: colors.textSecondary,
            onTap: onComment,
          ),
        ),
        SizedBox(
          width: _slot,
          // 已点赞的图标自带红色，且是 12 格满幅，不能再染色、也不放大
          child: _Action(
            asset: liked
                ? AppConstants.feedPraisedIcon
                : AppConstants.feedPraiseIcon,
            size: liked ? _praisedSize : _praiseSize,
            count: likedCount,
            color: colors.textSecondary,
            tinted: !liked,
            onTap: onPraise,
          ),
        ),
        const Spacer(),
        GestureDetector(
          onTap: onMore,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: SvgPicture.asset(
              AppConstants.moreIcon,
              width: 18,
              height: 18,
              colorFilter: ColorFilter.mode(
                colors.textTertiary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.asset,
    required this.size,
    required this.count,
    required this.color,
    this.tinted = true,
    this.onTap,
  });

  final String asset;

  /// 绘制尺寸（不是可见尺寸，见 [_ActionRow] 里的说明）
  final double size;

  final int count;
  final Color color;

  /// 单色图标统一染成 [color]；自带配色的（已点赞的红心）传 false
  final bool tinted;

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
          // 留白大的图标按原比例放大后，用 OverflowBox 塞回 16dp 的占位里：
          // 可见部分对齐 16dp，而后面数字的起点仍在占位 + 6dp
          SizedBox(
            width: FeedActionRow._iconBox,
            height: FeedActionRow._iconBox,
            child: OverflowBox(
              maxWidth: size,
              maxHeight: size,
              child: SvgPicture.asset(
                asset,
                width: size,
                height: size,
                colorFilter: tinted
                    ? ColorFilter.mode(color, BlendMode.srcIn)
                    : null,
              ),
            ),
          ),
          const SizedBox(width: FeedActionRow._iconGap),
          Text(
            formatCount(count),
            // 数字等宽：点赞数从 9 变 10 时，后面不会跟着挪
            style: AppTheme.numeric(
              TextStyle(fontSize: 12, height: 1.2, color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
