import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../components/mini_player/mini_player.dart';
import '../constants/app_constants.dart';
import '../theme/app_theme.dart';
import 'follow/follow_view.dart';
import 'home/home_view.dart';
import 'profile/profile_view.dart';

/// 主标签访问记录：首页常驻，关注 / 我的在第一次点进去前不挂载、不预拉数据。
/// 路由层共用它，会话恢复完成后只给已经打开过的标签补发加载。
class MainTabVisitGate {
  final Set<int> _visited = <int>{0};

  bool isVisited(int index) => _visited.contains(index);

  bool visit(int index) => _visited.add(index);
}

/// 主页面壳：底部三个图标 tab + 内容区。
///
/// 导航栏只有图标、没有文字标签，选中态深色、未选中灰色。
/// 用 IndexedStack 让 tab 切换不重建页面，数据与滚动位置都保留。
class MainPage extends StatefulWidget {
  const MainPage({super.key, this.visitGate});

  /// 由路由层注入，用来在会话恢复后判断「我的 / 关注」是否已经打开过；
  /// 不传时自己维护一份，离屏标签仍然不会在启动时挂载。
  final MainTabVisitGate? visitGate;

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _index = 0;
  late final MainTabVisitGate _visitGate =
      widget.visitGate ?? MainTabVisitGate();

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    // 背景交给主题（浅 #F4F7FA / 深 #151515），不要再写死浅色
    return Scaffold(
      // 内容要能滑到迷你播放器下面，底部渐隐才有东西可以淡出
      extendBody: true,
      body: MiniPlayerBodyInset(
        child: IndexedStack(
          index: _index,
          // IndexedStack 只隐藏不销毁，切走的页里动画仍会一直跑（「我的」页那颗
          // 会员徽章就是 3.85s 一轮的循环）。TickerMode 关掉才能真的停下来
          children: <Widget>[
            _buildTab(0, const HomeView()),
            _buildTab(1, const FollowView()),
            _buildTab(2, const ProfileView()),
          ],
        ),
      ),
      // 迷你播放器叠在底栏上方；放进 bottomNavigationBar，
      // Scaffold 会自动把内容区顶上去，不用各 tab 再留空白
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // 渐隐的实色端跟着底栏底色走，两者无缝接上
          MiniPlayerBar(scrimColor: colors.background),
          _buildBottomNav(colors),
        ],
      ),
    );
  }

  /// 没打开过的标签先放空占位：IndexedStack 不会触发它们的 initState，
  /// 关注流/我的页那 9 个启动请求就不会在首页首帧时抢带宽。
  /// 首次打开后一直留在树里，之后切走只关 TickerMode，状态和滚动位置照旧保留。
  Widget _buildTab(int index, Widget child) {
    if (!_visitGate.isVisited(index)) {
      return const SizedBox.shrink();
    }
    return TickerMode(enabled: _index == index, child: child);
  }

  Widget _buildBottomNav(AppColors colors) {
    return Container(
      // 底栏没有独立的底色，就是页面底色（#F4F7FA），
      // 所以 tab 区看不到和内容区之间的分界线
      color: colors.background,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: AppTheme.bottomNavHeight,
          child: Row(
            children: <Widget>[
              _buildNavItem(
                index: 0,
                asset: AppConstants.tabIconHome,
                label: AppConstants.bottomTabLabels[0],
                colors: colors,
              ),
              _buildNavItem(
                index: 1,
                asset: AppConstants.tabIconFollow,
                label: AppConstants.bottomTabLabels[1],
                colors: colors,
              ),
              _buildNavItem(
                index: 2,
                asset: AppConstants.tabIconMine,
                label: AppConstants.bottomTabLabels[2],
                colors: colors,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 图标是单色 SVG，用 srcIn 染色，选中/未选中只改颜色。
  Widget _buildNavItem({
    required int index,
    required String asset,
    required String label,
    required AppColors colors,
  }) {
    final bool selected = _index == index;
    return Expanded(
      child: Semantics(
        label: label,
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () {
            if (index == _index) {
              return;
            }
            _visitGate.visit(index);
            setState(() => _index = index);
          },
          child: Center(
            child: SvgPicture.asset(
              asset,
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(
                selected ? colors.textPrimary : colors.textTertiary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
