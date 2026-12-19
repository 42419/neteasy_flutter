import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/empty_hint.dart';
import '../../../components/skeleton.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import 'profile_action_rows.dart';
import 'profile_blur_backdrop.dart';
import 'profile_identity.dart';
import 'profile_list_tools.dart';
import 'profile_quick_entries.dart';
import 'profile_tab_bar.dart';

/// 「我的」页冷启动 / 首次加载时的骨架滚动页。
///
/// 快捷入口、大标签、小标签名称和底部操作行都是写死的，照常渲染真实组件；
/// 头像、昵称、统计、歌单计数、歌单行和听歌排行封面跟着用户数据走，铺骨架。
/// 头高、行高、封面尺寸照真实页取值，数据到达时页面不跳。
///
/// 只用一个 controller 驱动所有扫光；系统开了「减少动态效果」就退化成静态灰块。
class ProfileSkeletonScroll extends StatefulWidget {
  const ProfileSkeletonScroll({
    super.key,
    required this.nestedScrollKey,
    required this.controller,
    required this.extraTop,
    required this.headerHeight,
    required this.bottomPadding,
    required this.overlapHandle,
    required this.selectedTab,
    required this.selectedListTab,
    required this.onSelectTab,
    required this.onSelectListTab,
    required this.onQuickEntry,
  });

  /// 外层拿它读内层滚动位置做交接（见 ProfileView 的 handOff）。
  final GlobalKey<NestedScrollViewState> nestedScrollKey;
  final ScrollController controller;
  final double extraTop;
  final double headerHeight;
  final double bottomPadding;
  final SliverOverlapAbsorberHandle overlapHandle;
  final int selectedTab;
  final int selectedListTab;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<int> onSelectListTab;
  final ValueChanged<String> onQuickEntry;

  /// 骨架歌单行数：够铺满一屏，又让页面仍可滚动到静态操作行。
  static const int playlistRows = 8;

  @override
  State<ProfileSkeletonScroll> createState() => _ProfileSkeletonScrollState();
}

class _ProfileSkeletonScrollState extends State<ProfileSkeletonScroll>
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
    final bool showListTools = widget.selectedTab == 0;
    final double pinnedHeaderHeight =
        ProfileTabBar.height + (showListTools ? ProfileListTools.height : 0);

    final Widget body;
    if (widget.selectedTab == 0) {
      body = CustomScrollView(
        // 与真实列表一致：内层 clamping，下拉越界交给外层 Bouncing。
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: <Widget>[
          SliverOverlapInjector(handle: widget.overlapHandle),
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: Shimmer(
                animation: animation,
                child: Column(
                  children: <Widget>[
                    for (int i = 0; i < ProfileSkeletonScroll.playlistRows; i++)
                      _PlaylistRowSkeleton(index: i),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(child: _RecordRowSkeleton(animation: animation)),
          const SliverToBoxAdapter(child: ProfileActionRows()),
          SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding)),
        ],
      );
    } else {
      body = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: <Widget>[
          SliverOverlapInjector(handle: widget.overlapHandle),
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyHint(
              text: '播客 / 笔记暂未支持',
              padding: EdgeInsets.symmetric(vertical: 80),
            ),
          ),
        ],
      );
    }

    return NestedScrollView(
      key: widget.nestedScrollKey,
      controller: widget.controller,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) =>
          <Widget>[
            SliverToBoxAdapter(child: SizedBox(height: widget.extraTop)),
            SliverToBoxAdapter(
              child: SizedBox(
                height: widget.headerHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _IdentitySkeleton(animation: animation),
                    const Spacer(),
                    ProfileQuickEntries(onTapEntry: widget.onQuickEntry),
                    const SizedBox(height: 25),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: ProfileSheetCap()),
            SliverOverlapAbsorber(
              handle: widget.overlapHandle,
              sliver: SliverPersistentHeader(
                pinned: true,
                delegate: ProfilePinnedHeader(
                  height: pinnedHeaderHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ProfileTabBar(
                        selected: widget.selectedTab,
                        onSelect: widget.onSelectTab,
                      ),
                      if (showListTools)
                        ProfileListTools(
                          data: null,
                          loading: true,
                          animation: animation,
                          selected: widget.selectedListTab,
                          onSelect: widget.onSelectListTab,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
      body: body,
    );
  }
}

/// 头部身份区的骨架：头像 / 昵称 / 徽章行 / 四项统计都跟用户走。
///
/// 外层头部高度固定，快捷入口被 Spacer 压在底部，所以身份区骨块高度
/// 和真实内容差几 dp 也不会让下面的标签栏跳动。
class _IdentitySkeleton extends StatelessWidget {
  const _IdentitySkeleton({required this.animation});

  final Animation<double>? animation;

  static const List<double> _statWidths = <double>[44, 44, 36, 48];

  @override
  Widget build(BuildContext context) {
    final ProfileColors profileColors = AppTheme.profileOf(context);
    // 头部固定是深色底，骨块用半透明白；不能用页面底色的灰。
    final Color bone = AppTheme.faded(profileColors.onHeader, 0.16);
    return RepaintBoundary(
      child: Shimmer(
        animation: animation,
        child: Column(
          children: <Widget>[
            const SizedBox(height: 18),
            Container(
              width: ProfileIdentity.avatarSize,
              height: ProfileIdentity.avatarSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: profileColors.avatarRing, width: 2),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: profileColors.avatarGlow,
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: ClipOval(
                child: SkeletonBone(
                  width: ProfileIdentity.avatarSize,
                  height: ProfileIdentity.avatarSize,
                  radius: ProfileIdentity.avatarSize / 2,
                  color: bone,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 22,
              child: Center(
                child: SkeletonBone(width: 112, height: 18, color: bone),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 14,
              child: Center(
                child: SkeletonBone(width: 76, height: 11, color: bone),
              ),
            ),
            const SizedBox(height: 23),
            SizedBox(
              height: 17,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < _statWidths.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 18),
                    SkeletonBone(
                      width: _statWidths[i],
                      height: 14,
                      color: bone,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 歌单行骨架：48 封面 + 两行字，行高 68 跟真实 [ProfilePlaylistRow] 一致。
class _PlaylistRowSkeleton extends StatelessWidget {
  const _PlaylistRowSkeleton({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final double titleWidth = index.isEven ? 132 : 164;
    final double subtitleWidth = index % 3 == 0 ? 84 : 112;
    return SizedBox(
      height: AppTheme.listRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
        child: Row(
          children: <Widget>[
            const SkeletonBone(
              width: 48,
              height: 48,
              radius: AppTheme.radiusThumb,
            ),
            const SizedBox(width: 16),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonBone(width: titleWidth, height: 14),
                const SizedBox(height: 3),
                SkeletonBone(width: subtitleWidth, height: 11),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 听歌排行行的骨架：标题和「置顶」是固定文案，照常显示；
/// 封面与累计听歌数跟用户走，用骨块。
class _RecordRowSkeleton extends StatelessWidget {
  const _RecordRowSkeleton({required this.animation});

  final Animation<double>? animation;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      height: AppTheme.listRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
        child: Row(
          children: <Widget>[
            Shimmer(
              animation: animation,
              child: const SkeletonBone(
                width: 48,
                height: 48,
                radius: AppTheme.radiusThumb,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('听歌排行', style: AppTheme.listTitle(colors)),
                  const SizedBox(height: 3),
                  Shimmer(
                    animation: animation,
                    child: const SkeletonBone(width: 104, height: 11),
                  ),
                ],
              ),
            ),
            SvgPicture.asset(
              AppConstants.profilePinIcon,
              width: 13,
              height: 13,
              colorFilter: ColorFilter.mode(
                colors.textSecondary,
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(width: 3),
            Text('置顶', style: AppTheme.caption(colors)),
          ],
        ),
      ),
    );
  }
}
