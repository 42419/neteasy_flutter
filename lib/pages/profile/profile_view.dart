import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../components/app_toast.dart';
import '../../components/cross_fade_switcher.dart';
import '../../components/empty_hint.dart';
import '../../components/error_retry.dart';
import '../../components/pull_to_refresh.dart';
import '../../routes/app_nav.dart';
import '../../stores/profile_store.dart';
import '../../stores/session_store.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/profile_summary.dart';
import '../../viewmodels/user_profile.dart';
import 'widgets/profile_blur_backdrop.dart';
import 'widgets/profile_identity.dart';
import 'widgets/profile_list_tools.dart';
import 'widgets/profile_login_entry.dart';
import 'widgets/profile_playlist_list.dart';
import 'widgets/profile_quick_entries.dart';
import 'widgets/profile_skeleton.dart';
import 'widgets/profile_tab_bar.dart';
import 'widgets/profile_top_bar.dart';

/// 「我的」页。
///
/// 结构：深色模糊头像背景 → 工具栏 → 头像 / 昵称 / 会员徽章 → 统计行 →
/// 快捷入口 → 白色圆角面板（三个标签：音乐 / 播客 / 笔记，下面是歌单列表）。
///
/// 这里只做编排和两个页面级状态（选中的大标签、歌单小标签）：
/// 每一块 UI 都在 `widgets/` 下，滚动折叠靠订阅 [_scrollController]。
/// 目前只实现「音乐」标签；「播客」「笔记」点进去是占位提示。
class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  /// 当前选中的标签：0 音乐 / 1 播客 / 2 笔记
  int _tab = 0;

  /// 音乐标签下的小标签：0 近期 / 1 创建 / 2 收藏
  int _listTab = 0;

  /// 近期 / 创建 / 收藏三页的横向分页
  ///
  /// 「播客 / 笔记」时 PageView 不在树里；回到「音乐」时按当前小标签重建，
  /// 免得选中了「收藏」却因为 PageController 回到初始页而显示「近期」。
  /// keepPage 固定 false：页码始终由 _listTab + initialPage 显式决定，
  /// 不依赖 PageStorage 自动恢复（切账号 / 骨架期点选后它可能还是旧页）。
  PageController _listPageController = PageController(keepPage: false);

  /// 每次重建 PageController 都 +1，用作 PageView 的 key（PageStorageKey）：
  /// 强制新 PageView 按 initialPage 重新起步，同时把页码的 PageStorage
  /// 命名空间换成新的。快速「真实 → 骨架 → 真实」时上一棵 NestedScrollView
  /// 可能借 GlobalKey 复用，旧 PageView element 会带着旧 position（第 0 页）
  /// 活下来，只换 controller 的 initialPage 并不生效。
  int _listPageEpoch = 0;

  /// 滚动距离：模糊背景平移、顶部工具栏折叠与变色都看它
  final _HandoffScrollController _scrollController = _HandoffScrollController();

  /// 骨架页单独用的滚动控制器与吸顶 handle。
  /// 交叉淡出时骨架和真实页会同时挂载，共用同一个 controller / handle
  /// 会让一个位置被两个 Viewport 同时占用，直接触发框架断言。
  final _HandoffScrollController _skeletonScrollController =
      _HandoffScrollController();
  final SliverOverlapAbsorberHandle _skeletonPinnedHeaderHandle =
      SliverOverlapAbsorberHandle();

  /// 两棵 NestedScrollView 的 state：外层偏移走 controller 的 handOff，
  /// 内层 controller 是它内部创建的，只能等新树挂载后从 state 上取出来交接。
  final GlobalKey<NestedScrollViewState> _scrollViewKey =
      GlobalKey<NestedScrollViewState>();
  final GlobalKey<NestedScrollViewState> _skeletonScrollViewKey =
      GlobalKey<NestedScrollViewState>();

  /// 当前这一帧显示的是骨架（true）还是真实页（false）。过渡期以新进来的
  /// 那层为准，顶栏 / 背景的 [_scrollOffset] 据此挑选主 controller，
  /// 不能固定先读真实页：反方向切换时它会停在旧偏移上。
  bool _showSkeleton = true;

  /// 滚动手势可能来自真实页或骨架页；顶栏和背景都要跟着当前在滚的那棵
  late final Listenable _scrollListenable = Listenable.merge(<Listenable>[
    _scrollController,
    _skeletonScrollController,
  ]);
  late final Listenable _backdropListenable = Listenable.merge(<Listenable>[
    _scrollController,
    _skeletonScrollController,
    _extraTop,
  ]);

  /// 下拉刷新悬停时内容被垫下去的距离。背景是固定在滚动视图后面的，
  /// 要把这段也算进平移量，否则内容被推下去、背景留在原地，头部下沿会露出一条页面底色
  final ValueNotifier<double> _extraTop = ValueNotifier<double>(0);

  /// 吸顶标签栏的 overlap handle：外层 NestedScrollView 吸收它占掉的布局高度，
  /// 三个内层列表用 SliverOverlapInjector 让出这段高度，首行才不会被标签栏盖住。
  final SliverOverlapAbsorberHandle _pinnedHeaderHandle =
      SliverOverlapAbsorberHandle();

  /// 从「音乐」切到别的顶栏标签时 +1：PageView 会重建，给内层列表换新的
  /// PageStorageKey，避免回到音乐时恢复旧滚动位置、头部却已经回到顶部。
  int _listScrollEpoch = 0;

  /// 超过这个偏移，工具栏中间换成「小头像 + 昵称」
  static const double _collapseOffset = 100;

  /// 状态栏图标：压在深色头部上用浅色（白）图标，头部滚走后浅色主题换深色图标。
  /// 只设状态栏，导航栏不动——所以不用 `SystemUiOverlayStyle.light/dark`，
  /// 它们会把导航栏也一并改成黑 / 白。
  static const SystemUiOverlayStyle _lightStatusBar = SystemUiOverlayStyle(
    statusBarColor: AppTheme.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );
  static const SystemUiOverlayStyle _darkStatusBar = SystemUiOverlayStyle(
    statusBarColor: AppTheme.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  @override
  void initState() {
    super.initState();
    // 首帧之后再拉数据：登录态要先从 SessionStore 恢复
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<ProfileStore>().load();
      }
    });
  }

  @override
  void dispose() {
    _listPageController.dispose();
    _scrollController.dispose();
    _skeletonScrollController.dispose();
    _extraTop.dispose();
    _pinnedHeaderHandle.dispose();
    _skeletonPinnedHeaderHandle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SessionStore session = context.watch<SessionStore>();
    final ProfileStore store = context.watch<ProfileStore>();
    final ProfileSummary? data = store.data;

    if (!session.loggedIn) {
      if (session.authUncertain) {
        return SafeArea(
          child: ErrorRetry(
            message: session.restoreError ?? '登录态恢复失败，请重试',
            onRetry: session.retryRestore,
            style: AppTheme.caption(colors),
            spacing: 12,
          ),
        );
      }
      if (!session.restoring) {
        return SafeArea(child: _buildLoginEntry(context));
      }
      // 还在恢复登录态：不知道会落到哪个账号，先按骨架页占位，
      // 不能整页空白 + 转圈；头像、昵称和统计等身份确认后再铺真数据。
    }
    if (session.loggedIn && data == null && store.error != null) {
      return SafeArea(
        child: ErrorRetry(
          message: store.error!,
          onRetry: store.load,
          style: AppTheme.caption(colors),
          spacing: 12,
        ),
      );
    }

    // 恢复中即使 store 里残留了上一账号的数据也不能铺；等 session 确认后再用。
    final ProfileSummary? pageData = session.loggedIn ? data : null;
    _showSkeleton = pageData == null;
    final UserProfile? user = pageData?.user;
    final ProfileColors profileColors = AppTheme.profileOf(context);
    final bool darkTheme = Theme.of(context).brightness == Brightness.dark;
    // 状态栏 + 工具栏的总高。必须在这里（SafeArea 外面）取：
    // SafeArea 会把里面的 MediaQuery 顶部边距清零
    final double barBottom =
        MediaQuery.paddingOf(context).top + ProfileTopBar.height;
    final String avatarUrl = user?.avatarUrl ?? '';

    final Widget page = Stack(
      children: <Widget>[
        // 头像模糊出来的深色背景。它是固定的一层，随滚动整体平移，
        // 和头像、统计、快捷入口同步走——文字始终压在它上面，不会落到变浅的底上
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: ProfileBlurBackdrop.height,
          child: AnimatedBuilder(
            animation: _backdropListenable,
            // RepaintBoundary：模糊只画一次，滚动时只是整层平移
            child: RepaintBoundary(
              child: ProfileBlurBackdrop(avatarUrl: avatarUrl),
            ),
            builder: (BuildContext context, Widget? child) =>
                Transform.translate(
                  offset: Offset(0, _extraTop.value - _scrollOffset),
                  child: child,
                ),
          ),
        ),
        // 顶栏自己的底色：不能只等模糊头部被推走，否则会看到一条硬切的边。
        // 从透明渐变到页面底色，盖住状态栏 + 工具栏，文字再同步换色。
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: barBottom,
          child: AnimatedBuilder(
            animation: _scrollListenable,
            builder: (BuildContext context, Widget? child) {
              final double p = _barProgress(barBottom);
              // 只变 alpha，不插值 RGB；否则中间会混出偏暗的颜色。
              return ColoredBox(color: AppTheme.faded(colors.background, p));
            },
          ),
        ),
        SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              // 工具栏常驻；折叠只看滚动距离，颜色随背景下沿划过工具栏渐变
              AnimatedBuilder(
                animation: _scrollListenable,
                builder: (BuildContext context, Widget? child) {
                  final double p = _barProgress(barBottom);
                  return ProfileTopBar(
                    user: user,
                    collapsed: user != null && _scrollOffset > _collapseOffset,
                    color: Color.lerp(
                      profileColors.onHeader,
                      colors.textPrimary,
                      p,
                    )!,
                    mutedColor: Color.lerp(
                      profileColors.onHeaderMuted,
                      colors.textSecondary,
                      p,
                    )!,
                  );
                },
              ),
              Expanded(
                child: PullToRefresh(
                  onRefresh: _refresh,
                  extraTop: _extraTop,
                  // 指示器压在头像模糊出来的深色头部上：浅色主题那圈近黑描边
                  // 在里面几乎看不见，固定用头部的白字色
                  indicatorColor: profileColors.onHeader,
                  builder: (BuildContext context, double extraTop) =>
                      CrossFadeSwitcher(
                        child: _buildScrollView(
                          context,
                          data: pageData,
                          extraTop: extraTop,
                          headerHeight:
                              ProfileBlurBackdrop.sheetTop - barBottom,
                        ),
                      ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    // 状态栏图标跟着头部走：头部还罩在状态栏上就用白图标，滚走后再按主题换
    return AnimatedBuilder(
      animation: _scrollListenable,
      child: page,
      builder: (BuildContext context, Widget? child) =>
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: (darkTheme || _barProgress(barBottom) < 0.5)
                ? _lightStatusBar
                : _darkStatusBar,
            child: child!,
          ),
    );
  }

  /// 从页面顶部滚到「音乐 / 播客 / 笔记」吸顶，顶栏从深色头部前景
  /// 过渡到页面底色。吸顶那一刻进度正好到 1。
  double _barProgress(double barBottom) {
    final double end = ProfileBlurBackdrop.sheetTop - barBottom;
    return (_scrollOffset / end).clamp(0.0, 1.0);
  }

  Widget _buildScrollView(
    BuildContext context, {
    required ProfileSummary? data,
    required double extraTop,
    required double headerHeight,
  }) {
    final double bottomPadding = MediaQuery.paddingOf(context).bottom + 16;
    if (data == null) {
      // 真实页 → 骨架（切账号恢复中）：把当前真实页的偏移交给骨架，
      // 让淡出的旧页和淡入的骨架从同一位置开始。
      if (_scrollController.hasClients &&
          !_skeletonScrollController.hasClients) {
        _skeletonScrollController.handOff(_scrollController.offset);
        _scheduleInnerHandoff(
          _skeletonScrollViewKey,
          _innerOffsetOf(_scrollViewKey),
        );
      }
      return ProfileSkeletonScroll(
        nestedScrollKey: _skeletonScrollViewKey,
        controller: _skeletonScrollController,
        extraTop: extraTop,
        headerHeight: headerHeight,
        bottomPadding: bottomPadding,
        overlapHandle: _skeletonPinnedHeaderHandle,
        selectedTab: _tab,
        selectedListTab: _listTab,
        onSelectTab: _selectTab,
        onSelectListTab: _selectListTab,
        onQuickEntry: _onQuickEntry,
      );
    }
    // 骨架 → 真实页：骨架已经滚到哪，真实页就从哪开始，避免过渡首帧回顶、
    // 两层错位淡入（两者用独立 controller，必须显式交接）。
    if (!_scrollController.hasClients && _skeletonScrollController.hasClients) {
      _scrollController.handOff(_skeletonScrollController.offset);
      _scheduleInnerHandoff(
        _scrollViewKey,
        _innerOffsetOf(_skeletonScrollViewKey),
      );
    }
    // 真实页滑到别的歌单页（_listTab 跟着变）后进恢复态、期间又没点小标签：
    // PageView 卸载期间 controller 的 initialPage 还是旧值，重建前要按当前
    // _listTab 对齐，否则标签显示「收藏」、列表却回到「近期」。
    if (!_listPageController.hasClients &&
        _listPageController.initialPage != _listTab) {
      _listPageController.dispose();
      _listPageController = PageController(initialPage: _listTab, keepPage: false);
      _listPageEpoch += 1;
    }
    final ProfileSummary summary = data;
    final UserProfile user = summary.user;
    final bool showListTools = _tab == 0;
    final double pinnedHeaderHeight =
        ProfileTabBar.height + (showListTools ? ProfileListTools.height : 0);

    final Widget body;
    if (_tab == 0) {
      // 横向三页仍是 PageView，手指左右滑照旧；每页各自是独立的纵向
      // CustomScrollView，行用 SliverFixedExtentList 懒构建。外层 NestedScrollView
      // 负责把头部滚走、把吸顶标签栏钉住。
      body = PageView.builder(
        key: PageStorageKey<String>('profile-list-page-$_listPageEpoch'),
        controller: _listPageController,
        itemCount: 3,
        onPageChanged: _onListPageChanged,
        itemBuilder: (BuildContext context, int index) => ProfilePlaylistList(
          storageKey: PageStorageKey<String>(
            'profile-playlist-$_listScrollEpoch-$index',
          ),
          data: summary,
          user: user,
          index: index,
          bottomPadding: bottomPadding,
          overlapHandle: _pinnedHeaderHandle,
          onHeartMode: () => _toast('心动模式暂未支持'),
        ),
      );
    } else {
      body = CustomScrollView(
        // 同 ProfilePlaylistList：内层 clamping，下拉的越界交给外层 Bouncing。
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: <Widget>[
          SliverOverlapInjector(handle: _pinnedHeaderHandle),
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
      key: _scrollViewKey,
      controller: _scrollController,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      headerSliverBuilder: (BuildContext context, bool innerBoxIsScrolled) =>
          <Widget>[
            // 刷新悬停时撑住位置，松手与否都为 0
            SliverToBoxAdapter(child: SizedBox(height: extraTop)),
            // 头部块：高度固定为「面板顶边 - 工具栏底边」，这样它的下沿
            // 正好落在背景的 sheetTop 上，下面的圆角面板才和背景严丝合缝
            SliverToBoxAdapter(
              child: SizedBox(
                height: headerHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ProfileIdentity(user: user, data: summary),
                    const Spacer(),
                    ProfileQuickEntries(onTapEntry: _onQuickEntry),
                    // 快捷入口到面板顶边约 25dp（70px ÷ 2.81）
                    const SizedBox(height: 25),
                  ],
                ),
              ),
            ),
            // 白色圆角面板的顶边，盖在背景最下面一个圆角高度上
            const SliverToBoxAdapter(child: ProfileSheetCap()),
            // 标签栏 + “近期 / 创建 / 收藏”一起吸顶，滚过头部后固定在工具栏下面；
            // 用 absorber 把它的遮挡高度告诉内层三个列表的 injector。
            SliverOverlapAbsorber(
              handle: _pinnedHeaderHandle,
              sliver: SliverPersistentHeader(
                pinned: true,
                delegate: ProfilePinnedHeader(
                  height: pinnedHeaderHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ProfileTabBar(selected: _tab, onSelect: _selectTab),
                      if (showListTools)
                        ProfileListTools(
                          data: summary,
                          selected: _listTab,
                          onSelect: _selectListTab,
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

  /// 未登录：保留原来的登录引导卡片
  Widget _buildLoginEntry(BuildContext context) {
    return ProfileLoginEntry(onLogin: () => AppNav.openLogin(context));
  }

  void _selectTab(int index) {
    if (index == _tab) {
      return;
    }
    _resetScroll();
    _listScrollEpoch += 1;
    if (index == 0) {
      _listPageController.dispose();
      _listPageController = PageController(
        initialPage: _listTab,
        keepPage: false,
      );
      _listPageEpoch += 1;
    }
    setState(() => _tab = index);
  }

  void _selectListTab(int index) {
    if (index == _listTab) {
      return;
    }
    setState(() => _listTab = index);
    // 真实页在挂且不在淡出时才让横向 PageView 跟过去；骨架期（或真实页
    // 正在淡出、旧 PageView 还挂着）不能把动画打到旧 controller 上，
    // 直接按新选中项重建，等真实页再次挂载时直接落在选中的小标签。
    if (!_showSkeleton && _listPageController.hasClients) {
      _listPageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    _listPageController.dispose();
    _listPageController = PageController(initialPage: index, keepPage: false);
    _listPageEpoch += 1;
  }

  void _onListPageChanged(int index) {
    if (index != _listTab) {
      setState(() => _listTab = index);
    }
  }

  /// 主标签内容高度不同（音乐有长列表，播客 / 笔记是空态），
  /// 切回时旧的滚动偏移可能失效；先回到顶部。
  void _resetScroll() {
    // 过渡期只跳当前这层：把正在淡出的旧层也 jumpTo(0) 会让它在交叉淡化
    // 过程中突然回顶，像闪了一下。
    final List<ScrollController> controllers = _showSkeleton
        ? <ScrollController>[_skeletonScrollController, _scrollController]
        : <ScrollController>[_scrollController, _skeletonScrollController];
    for (final ScrollController controller in controllers) {
      if (controller.hasClients) {
        controller.jumpTo(0);
        break;
      }
    }
  }

  /// 当前生效那一层的滚动偏移；还没挂上 clients 时退到另一层，再不行按 0。
  ///
  /// 过渡期两棵树同时挂着：骨架 → 真实时以真实页为准（两者已通过 handOff
  /// 对齐），真实 → 骨架时以骨架为准；只认一个 controller 的话，切换首帧
  /// 顶栏 / 背景会从旧偏移跳回 0。
  double get _scrollOffset {
    final ScrollController primary = _showSkeleton
        ? _skeletonScrollController
        : _scrollController;
    final ScrollController fallback = _showSkeleton
        ? _scrollController
        : _skeletonScrollController;
    if (primary.hasClients) {
      return primary.offset;
    }
    if (fallback.hasClients) {
      return fallback.offset;
    }
    return 0;
  }

  void _onQuickEntry(String label) => _toast('$label暂未支持');

  Future<void> _refresh() async {
    final ProfileStore store = context.read<ProfileStore>();
    await store.load();
    if (!mounted) {
      return;
    }
    final String? error = store.refreshError;
    if (error != null) {
      _toast('刷新失败：$error');
    }
  }

  void _toast(String message) => showAppToast(context, message);

  /// 读 NestedScrollView 内层列表的偏移；横向翻页时可能同时挂着两页，
  /// ScrollController.offset 只允许单个 position，此时放弃交接（回顶）。
  double _innerOffsetOf(GlobalKey<NestedScrollViewState> key) {
    final ScrollController? inner = key.currentState?.innerController;
    if (inner == null || inner.positions.length != 1) {
      return 0;
    }
    return inner.offset;
  }

  /// 骨架与真实页交接内层滚动位置。外层偏移在 build 里通过 handOff 交给了
  /// 新 NestedScrollView 的 initialScrollOffset；内层 controller 由
  /// NestedScrollView 内部持有，只能等新树挂载完的第一帧再跳过去。
  /// 这一帧新层透明度还是 0，用户看不到跳动。
  void _scheduleInnerHandoff(
    GlobalKey<NestedScrollViewState> targetKey,
    double offset,
  ) {
    if (offset <= 0) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final NestedScrollViewState? state = targetKey.currentState;
      if (state == null || !mounted) {
        return;
      }
      final ScrollController inner = state.innerController;
      if (inner.positions.length != 1) {
        return;
      }
      final ScrollPosition position = inner.positions.single;
      if (!position.hasContentDimensions) {
        return;
      }
      // 目标列表比骨架短时不能硬跳到越界偏移，否则整段淡入都在回弹。
      final double max = position.maxScrollExtent > 0 ? position.maxScrollExtent : 0;
      final double target = offset.clamp(0.0, max).toDouble();
      if (position.pixels != target) {
        inner.jumpTo(target);
      }
    });
  }
}

/// 骨架与真实页交接时用的滚动控制器：可以先把另一棵树的偏移「交接」进来，
/// NestedScrollView 初始化外层位置时会读 controller.initialScrollOffset，
/// 新页第一次挂载就从交接值起步，而不是从 0 开始（顶栏 / 背景不会跳回顶部）。
/// 内层 controller 由 NestedScrollView 内部持有，只能挂载后另行 jumpTo。
class _HandoffScrollController extends ScrollController {
  double _handoffOffset = 0;

  void handOff(double offset) {
    _handoffOffset = offset;
  }

  @override
  double get initialScrollOffset => _handoffOffset;

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    // 交接值只对这次挂载生效。之后从错误页 / 登录入口等没有显式 handOff
    // 的路径重新挂载时回到 0，不能沿用上一次交接的旧偏移。
    _handoffOffset = 0;
  }
}
