import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';

/// 播放全部 / 换一批 / 多选。
///
/// 画在吸顶头部的底边上（见 [DailyHeaderDelegate]）：头部收起后这一行仍然钉在
/// 顶栏下面，歌曲列表从它下面滚过——官方录屏里就是这样，不要把它挪进列表。
/// 底边 52 = 8 + 40 + 4，改 padding 要同步 `actionBarHeight`。
class DailyActionBar extends StatelessWidget {
  const DailyActionBar({
    super.key,
    required this.refreshing,
    required this.onPlayAll,
    required this.onRefresh,
  });

  /// 「换一批」进行中：按钮里换成转圈，且不可再点
  final bool refreshing;

  /// 列表还没有内容时传 null：骨架期间「播放全部」不该能点
  final VoidCallback? onPlayAll;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final DailyColors daily = AppTheme.dailyOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.pagePadding, 8, 12, 4),
      child: SizedBox(
        height: 40,
        child: Row(
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlayAll,
              child: Row(
                children: <Widget>[
                  const _BrandPlayButton(),
                  const SizedBox(width: 10),
                  Text(
                    '播放全部',
                    style: TextStyle(fontSize: 16, color: colors.textPrimary),
                  ),
                ],
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: refreshing ? null : onRefresh,
              child: Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: daily.actionBorder),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: refreshing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.5),
                      )
                    : Text(
                        '换一批',
                        style: TextStyle(fontSize: 12, color: daily.actionText),
                      ),
              ),
            ),
            const SizedBox(width: 5),
            // 多选还没实现，先只放图标占位
            SvgPicture.asset(
              AppConstants.multiselectIcon,
              width: 25,
              height: 25,
              colorFilter: ColorFilter.mode(colors.iconPlay, BlendMode.srcIn),
            ),
          ],
        ),
      ),
    );
  }
}

/// 实心红圆 + 白色三角
class _BrandPlayButton extends StatelessWidget {
  const _BrandPlayButton();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: const BoxDecoration(
        color: AppTheme.brand,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.play_arrow_rounded,
        size: 13,
        color: AppTheme.colorsOf(context).onMedia,
      ),
    );
  }
}
