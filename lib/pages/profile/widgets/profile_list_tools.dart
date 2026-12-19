import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/skeleton.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/profile_summary.dart';

/// 「近期  创建²  收藏²」+ 右侧排序按钮。
///
/// 只有选中的那个用主文字色，其余压成次要色；点一下切换下面的列表。
/// 计数为 0 时不画上标——对空歌单也是不标。
class ProfileListTools extends StatelessWidget {
  const ProfileListTools({
    super.key,
    required this.data,
    required this.selected,
    required this.onSelect,
    this.loading = false,
    this.animation,
  });

  /// 首次加载时为 null：标签和图标照常显示，只有计数画骨架。
  final ProfileSummary? data;

  /// 0 近期 / 1 创建 / 2 收藏
  final int selected;

  final ValueChanged<int> onSelect;

  /// 计数还没拿到：在「创建 / 收藏」右上角铺 7×8 的骨架块。
  final bool loading;

  /// 骨架扫光动画；null 时退化成静态灰块。
  final Animation<double>? animation;

  /// 吸顶区域里的固定高度，和 [ProfileTabBar] 一起钉住。
  static const double height = 45;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      height: height,
      child: ColoredBox(
        color: colors.background,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pagePadding,
            18,
            AppTheme.pagePadding,
            10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: SvgPicture.asset(
                  AppConstants.profileRecentTabIcon,
                  width: 15,
                  height: 15,
                  colorFilter: ColorFilter.mode(
                    colors.textSecondary,
                    BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              _ListTab(
                label: '近期',
                count: 0,
                selected: selected == 0,
                onTap: () => onSelect(0),
              ),
              const SizedBox(width: 22),
              _ListTab(
                label: '创建',
                count: data?.createdPlaylists,
                selected: selected == 1,
                onTap: () => onSelect(1),
                loading: loading,
                animation: animation,
              ),
              const SizedBox(width: 22),
              _ListTab(
                label: '收藏',
                count: data?.collectedPlaylists,
                selected: selected == 2,
                onTap: () => onSelect(2),
                loading: loading,
                animation: animation,
              ),
              const Spacer(),
              // Icon(Icons.tune_rounded, size: 18, color: colors.textSecondary),
              SvgPicture.asset(
                AppConstants.moreIcon,
                width: 13,
                height: 13,
                colorFilter: ColorFilter.mode(
                  colors.textPrimary,
                  BlendMode.srcIn,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一个可点的小标签：名字 + 右上角计数（上标感靠 9sp 小字 + 顶部对齐）
///
/// [count] 为 null 表示这项统计没取到，只画名字。
class _ListTab extends StatelessWidget {
  const _ListTab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.loading = false,
    this.animation,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;
  final bool loading;
  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final int? total = count;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              height: 1.2,
              color: selected ? colors.textPrimary : colors.textSecondary,
            ),
          ),
          if (loading)
            Padding(
              padding: const EdgeInsets.only(left: 3, top: 1),
              child: Shimmer(
                animation: animation,
                child: const SkeletonBone(width: 7, height: 8, radius: 2),
              ),
            )
          else if (total != null && total > 0)
            Padding(
              padding: const EdgeInsets.only(left: 1),
              child: Text(
                '$total',
                style: TextStyle(
                  fontSize: 9,
                  height: 1.2,
                  color: colors.textTertiary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
