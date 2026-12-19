import 'package:material_ui/material_ui.dart';

import '../../../components/pull_to_refresh.dart';
import '../../../components/skeleton.dart';
import '../../../theme/app_theme.dart';
import 'follow_strip.dart';
import 'follow_tabs.dart';

/// 「关注」页冷启动 / 首次加载时的骨架。
///
/// 顶栏在页面外已经固定显示；这里的「我的关注」+ 全部/音乐人/朋友也是写死的，
/// 照常渲染真实 [FollowTabs]；头像条和动态流跟着用户数据走，铺骨架。
/// 收藏的几何与 [FollowStrip] / [FollowFeedItem] 对齐：圆 52、头像 40、行高一致。
/// 只用一个 controller 驱动所有扫光，减少动态效果时退化成静态灰块。
class FollowSkeleton extends StatefulWidget {
  const FollowSkeleton({
    super.key,
    required this.onRefresh,
    required this.selectedTab,
    required this.onSelectTab,
  });

  /// 加载态也允许下拉刷新
  final Future<void> Function() onRefresh;

  /// 0 全部 / 1 音乐人 / 2 朋友；切标签时仍走真实 [FollowTabs]
  final int selectedTab;
  final ValueChanged<int> onSelectTab;

  @override
  State<FollowSkeleton> createState() => _FollowSkeletonState();
}

class _FollowSkeletonState extends State<FollowSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool animate =
        !(MediaQuery.maybeReduceMotionOf(context) ?? false) &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? animation = _controller.isAnimating
        ? _controller
        : null;
    final AppColors colors = AppTheme.colorsOf(context);
    return PullToRefresh(
      onRefresh: widget.onRefresh,
      builder: (BuildContext context, double extraTop) => CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: <Widget>[
          SliverToBoxAdapter(child: SizedBox(height: extraTop)),
          SliverToBoxAdapter(child: _AvatarStripSkeleton(animation: animation)),
          SliverToBoxAdapter(
            child: FollowTabs(
              selected: widget.selectedTab,
              onSelect: widget.onSelectTab,
            ),
          ),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Shimmer(
                animation: animation,
                child: Column(
                  children: <Widget>[
                    const _FeedCardSkeleton(showPics: true),
                    Divider(height: 0.5, thickness: 0.5, color: colors.divider),
                    const _FeedCardSkeleton(),
                    Divider(height: 0.5, thickness: 0.5, color: colors.divider),
                    const _FeedCardSkeleton(showPics: true),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
          ),
        ],
      ),
    );
  }
}

/// 头像条骨架：圆 52、每格 71，与 [FollowStrip] 的节奏一致。
/// 乐迷团和联系人都是动态的，所以整条都用骨块；底部「全部好友」入口
/// 的固定位置也被骨块代替，等真实头像条出现再一起出来。
class _AvatarStripSkeleton extends StatelessWidget {
  const _AvatarStripSkeleton({required this.animation});

  final Animation<double>? animation;

  static const double _slotWidth = 71;
  static const double _avatarSize = 52;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Shimmer(
        animation: animation,
        child: SizedBox(
          height: FollowStrip.height,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.pagePadding,
            ),
            itemCount: 6,
            itemBuilder: (BuildContext context, int index) =>
                const _AvatarSlotSkeleton(),
          ),
        ),
      ),
    );
  }
}

class _AvatarSlotSkeleton extends StatelessWidget {
  const _AvatarSlotSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _AvatarStripSkeleton._slotWidth,
      child: Column(
        children: <Widget>[
          const SizedBox(height: 8),
          const SkeletonBone(
            width: _AvatarStripSkeleton._avatarSize,
            height: _AvatarStripSkeleton._avatarSize,
            radius: _AvatarStripSkeleton._avatarSize / 2,
          ),
          const SizedBox(height: 9),
          const SkeletonBone(width: 34, height: 10),
        ],
      ),
    );
  }
}

/// 一条动态卡片的骨架：40 圆头像 + 昵称/时间 + 正文 + 可选三图 + 动作条。
class _FeedCardSkeleton extends StatelessWidget {
  const _FeedCardSkeleton({this.showPics = false});

  /// 带三张方图的卡片；纯文字卡片不画，避免每条都长一个样
  final bool showPics;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.pagePadding,
        20,
        AppTheme.pagePadding,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SkeletonBone(width: 40, height: 40, radius: 20),
          const SizedBox(width: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double width = constraints.maxWidth;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SkeletonBone(width: 104, height: 14),
                    const SizedBox(height: 6),
                    const SkeletonBone(width: 52, height: 10),
                    const SizedBox(height: 12),
                    SkeletonBone(width: width * 0.92, height: 15),
                    const SizedBox(height: 8),
                    SkeletonBone(width: width * 0.72, height: 15),
                    if (showPics) ...<Widget>[
                      const SizedBox(height: 10),
                      _PicGridSkeleton(width: width),
                    ],
                    const SizedBox(height: 5),
                    SizedBox(
                      height: 54,
                      child: Row(
                        children: <Widget>[
                          for (int i = 0; i < 3; i++) ...<Widget>[
                            if (i > 0) const SizedBox(width: 24),
                            const SkeletonBone(
                              width: 18,
                              height: 18,
                              radius: 9,
                            ),
                            const SizedBox(width: 6),
                            const SkeletonBone(width: 24, height: 11),
                          ],
                          const Spacer(),
                          const SkeletonBone(width: 16, height: 16),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 三列方图，1dp 间距，外圈 8dp 圆角——与真实多图网格一致。
class _PicGridSkeleton extends StatelessWidget {
  const _PicGridSkeleton({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final double side = (width - 2) / 3;
    return Row(
      children: <Widget>[
        for (int i = 0; i < 3; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 1),
          SkeletonBone(width: side, height: side, radius: AppTheme.radiusCard),
        ],
      ],
    );
  }
}
