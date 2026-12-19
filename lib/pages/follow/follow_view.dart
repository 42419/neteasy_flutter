import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../components/app_toast.dart';
import '../../components/cross_fade_switcher.dart';
import '../../components/error_retry.dart';
import '../../components/pull_to_refresh.dart';
import '../../routes/app_nav.dart';
import '../../stores/follow_store.dart';
import '../../stores/session_store.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/feed_event.dart';
import '../search/search_page.dart';
import 'widgets/follow_feed_item.dart';
import 'widgets/follow_skeleton.dart';
import 'widgets/follow_states.dart';
import 'widgets/follow_strip.dart';
import 'widgets/follow_tabs.dart';
import 'widgets/follow_top_bar.dart';

/// 「关注」页（底部导航第二个 tab）。
///
/// 结构：顶栏 → 头像条 → 「我的关注」+ 全部/音乐人/朋友 → 动态流。
/// 只做编排：数据在 [FollowStore]，每块 UI 在 `widgets/` 下。
///
/// 三个标签是**客户端过滤**（服务端没有按关系分流的参数）：
/// 音乐人看 `userType == 2`，朋友看互关，其余只在「全部」里出现。
/// 过滤完再套 [FollowStore.visibleOf]（只留近 3 天），
/// 所以每个标签各算各的，切到没内容的标签就会是空态。
///
/// 这个流**不分页**：关注 tab 只给这么多，更多内容在「全部动态」页，
/// 所以列表到底就显示「你关心的动态看完啦」。
class FollowView extends StatefulWidget {
  const FollowView({super.key});

  @override
  State<FollowView> createState() => _FollowViewState();
}

class _FollowViewState extends State<FollowView> {
  /// 0 全部 / 1 音乐人 / 2 朋友
  int _tab = 0;

  /// 各标签的空态文案（前两条是截图上原文，全部那条按同一句式补）
  static const List<String> _emptyTexts = <String>[
    '关注的人近3天没有新动态',
    '关注的音乐人近3天没有新动态',
    '关注的好友近3天没有新动态',
  ];

  @override
  void initState() {
    super.initState();
    // 首帧之后再拉：登录态要先从 SessionStore 恢复
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<FollowStore>().load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SessionStore session = context.watch<SessionStore>();
    final FollowStore store = context.watch<FollowStore>();

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          FollowTopBar(
            onSearch: () => SearchPage.open(context),
            onCompose: () => _toast('发布动态暂未支持'),
          ),
          // 骨架 → 真实内容、恢复中 → 游客/错误都走交叉淡入淡出，不能硬切。
          // 标签和顶栏在骨架与真实页里是同一套组件，重叠过渡时不会闪动。
          Expanded(
            child: CrossFadeSwitcher(
              child: _buildBody(context, session, store, colors),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SessionStore session,
    FollowStore store,
    AppColors colors,
  ) {
    if (!session.loggedIn) {
      if (session.restoring) {
        // 恢复登录态时还不知道会不会登录：先铺骨架，固定标签照常显示。
        return _buildSkeleton();
      }
      if (session.authUncertain) {
        return ErrorRetry(
          message: session.restoreError ?? '登录态恢复失败，请重试',
          onRetry: session.retryRestore,
          style: AppTheme.caption(colors),
          spacing: 12,
        );
      }
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: FollowGuestState(onLogin: _openLogin),
      );
    }
    final String? error = store.error;
    if (error != null && store.events.isEmpty) {
      return ErrorRetry(
        message: error,
        onRetry: store.load,
        style: AppTheme.caption(colors),
        spacing: 12,
      );
    }
    // 首次加载（还没完成过一次请求）也走骨架：不能先闪一帧「没有动态」的空态。
    if (store.loading || !store.loaded) {
      return _buildSkeleton();
    }

    final List<FeedEvent> visible = FollowStore.visibleOf(
      _visibleEvents(store),
    );

    return PullToRefresh(
      onRefresh: _refresh,
      builder: (BuildContext context, double extraTop) => CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: <Widget>[
          SliverToBoxAdapter(child: SizedBox(height: extraTop)),
          SliverToBoxAdapter(
            child: FollowStrip(
              contacts: store.stripContacts,
              showFansGroup: store.hasFansGroup,
              onFansGroup: () => _toast('乐迷团暂未支持'),
              onContact: (FollowContact contact) =>
                  _toast('${contact.user.displayName}主页暂未支持'),
              onAllFriends: () => _toast('全部好友暂未支持'),
            ),
          ),
          SliverToBoxAdapter(
            child: FollowTabs(
              selected: _tab,
              onSelect: (int index) => setState(() => _tab = index),
            ),
          ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: <Widget>[
                  FollowEmptyState(
                    text: _emptyTexts[_tab],
                    onViewAll: () => _toast('全部动态暂未支持'),
                  ),
                  const FollowBottomTip(),
                ],
              ),
            )
          else ...<Widget>[
            SliverList.separated(
              itemCount: visible.length,
              itemBuilder: (BuildContext context, int i) => FollowFeedItem(
                event: visible[i],
                onForward: () => _toast('转发暂未支持'),
                onComment: () => _openDetail(visible[i], openAtComments: true),
                onOpenDetail: () => _openDetail(visible[i]),
                onPraise: () => _toast('点赞暂未支持'),
                onMore: () => _toast('更多操作暂未支持'),
                onPlaylist: () => _openPlaylist(visible[i]),
                onSong: () => _toast('播放页暂未支持'),
              ),
              separatorBuilder: (BuildContext context, int index) =>
                  Divider(height: 0.5, thickness: 0.5, color: colors.divider),
            ),
            SliverToBoxAdapter(
              child: FollowEndState(onViewAll: () => _toast('全部动态暂未支持')),
            ),
          ],
          // extendBody 下 Scaffold 把底栏总高写进 MediaQuery 的 padding，
          // 用它留白，最后一行才不会被迷你播放器压住
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeleton() {
    // 交叉淡出时骨架和真实列表会同时挂载；真实列表没有显式 controller，
    // 会继承路由级 PrimaryScrollController。骨架若也继承，两个 Scrollable
    // 会同时挂到同一个 controller 上，任何读 offset 的消费者都会触发断言，
    // 所以骨架单独禁用继承（真实列表的默认行为保持不变）。
    return PrimaryScrollController.none(
      child: FollowSkeleton(
        onRefresh: _refresh,
        selectedTab: _tab,
        onSelectTab: (int index) => setState(() => _tab = index),
      ),
    );
  }

  /// 按标签过滤；「全部」不做过滤
  List<FeedEvent> _visibleEvents(FollowStore store) {
    switch (_tab) {
      case 1:
        return store.events
            .where((FeedEvent e) => e.isArtist)
            .toList(growable: false);
      case 2:
        return store.events
            .where((FeedEvent e) => e.isFriend)
            .toList(growable: false);
      default:
        return store.events;
    }
  }

  /// 打开动态详情：评论按钮进来时直接滚到评论区
  void _openDetail(FeedEvent event, {bool openAtComments = false}) {
    AppNav.openEventDetail(context, event, atComments: openAtComments);
  }

  void _openLogin() => AppNav.openLogin(context);

  /// 动态里分享的歌单：详情页还没有，先给一句提示（统一走 AppNav）
  void _openPlaylist(FeedEvent event) {
    final FeedPlaylist? playlist = event.playlist;
    if (playlist == null) {
      return;
    }
    if (!AppNav.openResource(
      context,
      ResourceKind.playlist,
      id: playlist.id,
      title: playlist.name,
    )) {
      _toast('歌单详情暂未支持');
    }
  }

  Future<void> _refresh() async {
    final FollowStore store = context.read<FollowStore>();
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
}
