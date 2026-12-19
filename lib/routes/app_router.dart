import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api_client.dart';
import '../viewmodels/feed_event.dart';
import '../api/backend_launcher.dart';
import '../api/ncm_repository.dart';
import '../pages/daily/daily_recommend_page.dart';
import '../pages/follow/event_detail_page.dart';
import '../pages/login/login_view.dart';
import '../pages/playlist/playlist_detail_page.dart';
import '../pages/search/search_page.dart';
import '../pages/main_page.dart';
import '../player/netease_audio_handler.dart';
import '../stores/daily_store.dart';
import '../stores/feed_comment_store.dart';
import '../stores/follow_store.dart';
import '../stores/playlist_detail_store.dart';
import '../viewmodels/playlist.dart';
import '../stores/home_store.dart';
import '../stores/player_store.dart';
import '../stores/profile_store.dart';
import '../stores/session_store.dart';
import '../stores/session_bootstrap.dart';
import '../stores/search_home_cache.dart';
import '../theme/app_theme.dart';
import '../api/cookie_store.dart';
import '../api/home_snapshot_store.dart';
import '../viewmodels/home_snapshot.dart';

/// 全局的 SnackBar 入口：播放器的提示（无法播放、只能试听）不属于任何一个页面，
/// 要从页面树外面弹出来。
final GlobalKey<ScaffoldMessengerState> _messengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// 应用根 Widget：注入 Provider + 主题 + 根页面。
///
/// 启动顺序有讲究：先 `session.restore()` 恢复登录态，再 `home.load()` 拉首页。
/// 反过来的话首次 load 读到的 uid 还是 null，「我的歌单」会漏掉一次。
Widget getRootWidget({
  required CookieStore cookieStore,
  required Map<String, String> cookies,
  required NeteaseAudioHandler audioHandler,
  HomeSnapshot? cached,
}) {
  final ApiClient api = ApiClient(
    cookieStore: cookieStore,
    initialCookies: cookies,
  );
  final NcmRepository repo = NcmRepository(api);
  // 搜索首页的默认词、榜单与榜单歌曲按进程缓存：冷启动后第一次进入搜索页
  // 才请求，之后退出再进都复用这一份，不随 SearchPage 销毁
  final SearchHomeCache searchHomeCache = SearchHomeCache(repo);
  final SessionStore session = SessionStore(repo, api);
  // 每日推荐页的数据挂在全局：首页加载时会用同一份响应预热它，
  // 进页面就不用再等一次 `/recommend/songs`
  final DailyStore daily = DailyStore(repo);
  final HomeStore home = HomeStore(
    repo,
    uidProvider: () => session.uid,
    nicknameProvider: () => session.profile?.nickname,
    snapshotStore: HomeSnapshotStore(),
    dailyFeed: daily,
  );
  final ProfileStore profile = ProfileStore(
    repo,
    uidProvider: () => session.uid,
  );
  // 关注页：动态流和头像条都要求登录，未登录时它只清空不发请求
  final FollowStore follow = FollowStore(
    repo,
    loggedInProvider: () => session.profile != null,
  );
  // 主标签懒挂载：首页之外的「关注 / 我的」在首次点击前不发请求。
  // 会话恢复回调只在标签已经打开过时补加载；没打开过的等首次挂载再拉。
  final MainTabVisitGate visitGate = MainTabVisitGate();

  // 播放地址要现取：把仓库接给后台音频服务
  audioHandler.urlResolver = repo.songUrl;
  // 取地址前先确认本地后端还在（息屏 / 进程回收后可能只剩缓存端口）
  audioHandler.ensureServerReady = BackendLauncher.ensureReachable;
  // 听歌上报：播完或切歌时带上实际听的秒数；没登录不报
  audioHandler.scrobbler = (int songId, int? sourceId, int seconds) async {
    await repo.scrobble(songId, sourceId: sourceId, seconds: seconds);
  };
  // 只有账号身份已确认才上报：恢复失败时本地 cookie 仍在，不能拿它继续写听歌记录
  audioHandler.canScrobble = () => session.loggedIn;
  final PlayerStore player = PlayerStore(audioHandler);
  player.messages.listen((String message) {
    final ScaffoldMessengerState? messenger = _messengerKey.currentState;
    if (messenger == null) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  });

  // 登录/登出后所有按账号区分的数据都要先丢再拉。每日推荐、首页、评论、
  // 歌单详情和「我的」页都可能带着上一个身份的收藏、点赞或昵称。
  session.onLoginChanged = () {
    daily.clear();
    home.reset();
    FeedCommentStore.clearCache();
    PlaylistDetailStore.clearCache();
    home.load();
    follow.reset();
    if (visitGate.isVisited(2)) {
      profile.load();
    }
    if (visitGate.isVisited(1)) {
      follow.load();
    }
  };
  // 有本地凭证时先把账号快照只读铺上；账号接口失败不能当游客清数据，
  // 由编排器保留 cookie/快照并退避重试，确认结果后才刷新或清理。
  final SessionBootstrap bootstrap = SessionBootstrap(
    session: session,
    home: home,
    cached: cached,
    loadProfile: () {
      if (visitGate.isVisited(2)) {
        profile.load();
      }
    },
    loadFollow: () {
      if (visitGate.isVisited(1)) {
        follow.load();
      }
    },
  );
  unawaited(bootstrap.start());

  final Widget providers = MultiProvider(
    providers: [
      // 页面直接要仓库的地方（动态详情拉评论）从这里取
      Provider<NcmRepository>.value(value: repo),
      Provider<SearchHomeCache>.value(value: searchHomeCache),
      ChangeNotifierProvider<SessionStore>.value(value: session),
      ChangeNotifierProvider<HomeStore>.value(value: home),
      ChangeNotifierProvider<DailyStore>.value(value: daily),
      ChangeNotifierProvider<ProfileStore>.value(value: profile),
      ChangeNotifierProvider<FollowStore>.value(value: follow),
      ChangeNotifierProvider<PlayerStore>.value(value: player),
    ],
    child: MaterialApp(
      title: 'neteasy',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      // 全局 edge-to-edge：所有路由都让内容铺到状态栏/导航栏下面，
      // 系统栏保持透明；「我的」页会再用自己的 AnnotatedRegion 覆盖图标色。
      builder: (BuildContext context, Widget? child) =>
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: AppTheme.systemUiOverlayStyle(context),
            child: child ?? const SizedBox.shrink(),
          ),
      // 闪屏不在这里做：Android 12+ 的系统启动屏会盖到首帧绘制完成，
      // Dart 动画在这段时间不会显示，改由 MainActivity 的原生覆盖层接管。
      // 根页走 home，命名路由只登记其余页面
      home: MainPage(visitGate: visitGate),
      routes: getRootRoute(),
    ),
  );
  // 生命周期挂在 Provider 外层：退后台时停掉账号确认的退避计时器，
  // 回前台立刻补一次；其余页面状态和 Provider 不动。
  return _AppLifecycleBridge(
    onBackground: () {
      bootstrap.pauseForBackground();
      session.pauseBackground();
    },
    onForeground: () {
      bootstrap.resumeFromForeground();
      session.resumeForeground();
    },
    child: providers,
  );
}

/// 只负责把 `resumed` / 进入后台翻译成回调；不持有业务状态，也不触发重建。
class _AppLifecycleBridge extends StatefulWidget {
  const _AppLifecycleBridge({
    required this.child,
    required this.onBackground,
    required this.onForeground,
  });

  final Widget child;
  final VoidCallback onBackground;
  final VoidCallback onForeground;

  @override
  State<_AppLifecycleBridge> createState() => _AppLifecycleBridgeState();
}

class _AppLifecycleBridgeState extends State<_AppLifecycleBridge>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        widget.onForeground();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        widget.onBackground();
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 命名路由表。根页在 `MaterialApp.home`，这里不登记 '/'。
///
/// 目前没有调用方，登记它是为了以后的通知点击 / 深链有落点：
/// 外部只需带一个路由名和可选参数，不必知道页面的构造签名。
/// 新增页面的入口请优先走 `AppNav`，需要按名字跳转时再补一条。
Map<String, WidgetBuilder> getRootRoute() {
  return <String, WidgetBuilder>{
    AppRoutes.login: (BuildContext context) => const LoginView(),
    AppRoutes.daily: (BuildContext context) => const DailyRecommendPage(),
    AppRoutes.search: (BuildContext context) => const SearchPage(),
    AppRoutes.eventDetail: (BuildContext context) {
      final Object? args = ModalRoute.of(context)?.settings.arguments;
      return args is FeedEvent
          ? EventDetailPage(event: args)
          : const SizedBox.shrink();
    },
    AppRoutes.playlist: (BuildContext context) {
      final Object? args = ModalRoute.of(context)?.settings.arguments;
      if (args is Playlist) {
        return PlaylistDetailPage(playlistId: args.id, preview: args);
      }
      if (args is int) {
        return PlaylistDetailPage(playlistId: args);
      }
      return const SizedBox.shrink();
    },
  };
}

/// 命名路由的名字。只放这里，不要在调用点裸写字符串。
class AppRoutes {
  AppRoutes._();

  static const String login = '/login';
  static const String daily = '/daily';
  static const String search = '/search';
  static const String eventDetail = '/event';
  static const String playlist = '/playlist';
}
