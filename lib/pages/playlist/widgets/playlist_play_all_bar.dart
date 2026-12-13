import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/brand_play_button.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';

/// 「播放全部」区（白内容区顶边 → 第一行歌曲之间，共 72dp）。
///
/// 几何来自官方真机 UI 树（单位 dp，设备 406.67 宽）：
/// - 红圆 (19, 322.67) 38×38，相对区顶 21.33；
/// - 「播放全部」文字 left 70、相对区顶 20.67，行盒高 20（16sp）；
/// - 副标题相对区顶 45.67，行盒高 14（12sp），与标题间距 5；
/// - 右侧三个 24×24 图标：x 282.67 / 324.67 / 366.67，右边距 16，间距 18。
/// - 右侧三个图标墨迹中心 x 294.67 / 336.67 / 378.67（42dp 槽位，中心 y 341.33）。
class PlaylistPlayAllBar extends StatelessWidget {
  const PlaylistPlayAllBar({
    super.key,
    required this.likedMusic,
    required this.subtitle,
    required this.onPlayAll,
    required this.onPrimaryAction,
    required this.onDownload,
    required this.onMultiSelect,
  });

  final bool likedMusic;
  final String subtitle;

  /// 列表为空时传 null：不可点
  final VoidCallback? onPlayAll;

  /// 普通歌单=收藏歌单；我喜欢的音乐=筛选
  final VoidCallback onPrimaryAction;
  final VoidCallback onDownload;
  final VoidCallback onMultiSelect;

  /// 整个区域高度
  static const double height = 72;

  /// 区顶到红圆顶
  static const double circleTop = 21.33;

  /// 区顶到文字行盒顶
  static const double titleTop = 20.0;

  /// 区顶到右侧图标顶
  static const double actionsTop = 19;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      height: height,
      child: Stack(
        children: <Widget>[
          // 播放全部的点击区：官方从 16 开始，宽 155、高 51
          Positioned(
            left: 16,
            top: 14.67,
            width: 155,
            height: 51,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPlayAll,
              child: const SizedBox.expand(),
            ),
          ),
          const Positioned(
            left: 19,
            top: circleTop,
            child: BrandPlayButton(size: 38),
          ),
          Positioned(
            left: 70,
            top: titleTop,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '播放全部',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 14 / 12,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 7,
            top: actionsTop,
            child: Row(
              children: <Widget>[
                _ActionIcon(
                  icon: likedMusic
                      ? AppConstants.playlistFilterIcon
                      : AppConstants.heartModeIcon,
                  width: 19.3,
                  height: 19.3,
                  onTap: onPrimaryAction,
                ),
                _ActionIcon(
                  icon: AppConstants.playlistDownloadIcon,
                  width: 19.3,
                  height: 18.5,
                  onTap: onDownload,
                ),
                _ActionIcon(
                  icon: AppConstants.multiselectIcon,
                  width: 26.5,
                  height: 24.5,
                  onTap: onMultiSelect,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.width,
    required this.height,
    required this.onTap,
  });

  final String icon;
  final double width;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 42,
        height: 42,
        child: Center(
          child: SvgPicture.asset(
            icon,
            width: width,
            height: height,
            fit: BoxFit.contain,
            colorFilter: ColorFilter.mode(colors.textPrimary, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}
