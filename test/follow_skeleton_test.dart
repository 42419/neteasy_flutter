import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/components/skeleton.dart';
import 'package:neteasy_flutter/pages/follow/follow_view.dart';
import 'package:neteasy_flutter/pages/follow/widgets/follow_feed_item.dart';
import 'package:neteasy_flutter/pages/follow/widgets/follow_skeleton.dart';
import 'package:neteasy_flutter/pages/follow/widgets/follow_tabs.dart';
import 'package:neteasy_flutter/stores/follow_store.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';
import 'package:neteasy_flutter/viewmodels/feed_event.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';
import 'package:provider/provider.dart';

/// 「关注」页冷启动 / 首次加载：固定顶栏和筛选标签先出，头像条和动态流铺骨架。
void main() {
  FeedEvent event({required int id, String text = '秋天真好'}) {
    return FeedEvent(
      id: id,
      type: FeedEvent.typeText,
      timeMs: DateTime.now().millisecondsSinceEpoch,
      user: const FeedUser(uid: 100, nickname: '好友甲'),
      text: text,
    );
  }

  Future<void> pumpFollow(
    WidgetTester tester, {
    required _FakeFollowStore store,
    required _FakeSessionStore session,
  }) async {
    tester.view.physicalSize = const Size(1220, 2712);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(store, session));
    await tester.pump();
  }

  testWidgets('恢复登录态时先铺骨架：顶栏与筛选标签真实显示，不出现转圈', (WidgetTester tester) async {
    final _FakeFollowStore store = _FakeFollowStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: false,
      restoringState: true,
    );
    await pumpFollow(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(FollowSkeleton), findsOneWidget);
    expect(find.byType(Shimmer), findsWidgets);
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(find.text('关注'), findsOneWidget);
    expect(find.text('我的关注'), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
    expect(find.text('音乐人'), findsOneWidget);
    expect(find.text('朋友'), findsOneWidget);
    expect(find.text('登录后查看关注动态'), findsNothing);
    expect(find.byType(FollowFeedItem), findsNothing);

    // 筛选标签是真实控件：骨架期也能点，选中态立即变化。
    await tester.tap(find.text('音乐人'));
    await tester.pump();
    expect(tester.widget<FollowTabs>(find.byType(FollowTabs)).selected, 1);

    // 恢复后发现是游客：骨架退出，换成登录引导，不能卡住。
    session.settle(loggedIn: false);
    await tester.pumpAndSettle();
    expect(find.byType(FollowSkeleton), findsNothing);
    expect(find.text('登录后查看关注动态'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已登录首次加载走骨架，数据到达后切换为真实动态列表', (WidgetTester tester) async {
    final _FakeFollowStore store = _FakeFollowStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpFollow(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(FollowSkeleton), findsOneWidget);
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(find.byType(FollowFeedItem), findsNothing);
    expect(find.text('我的关注'), findsOneWidget);
    expect(store.loadCalls, 1, reason: '首帧后挂载拉一次');

    store.publish(
      events: <FeedEvent>[
        event(id: 1),
        event(id: 2, text: '第二條'),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.byType(FollowSkeleton), findsNothing);
    expect(find.byType(SkeletonBone), findsNothing);
    expect(find.byType(FollowFeedItem), findsNWidgets(2));
    expect(find.text('好友甲'), findsNWidgets(2));
    expect(find.text('第二條'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('加载完成但确实没有动态：落到空态而不是永远停骨架', (WidgetTester tester) async {
    final _FakeFollowStore store = _FakeFollowStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpFollow(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FollowSkeleton), findsOneWidget);

    store.publish(events: const <FeedEvent>[], loading: false, loaded: true);
    await tester.pumpAndSettle();
    expect(find.byType(FollowSkeleton), findsNothing);
    expect(find.byType(SkeletonBone), findsNothing);
    expect(find.text('关注的人近3天没有新动态'), findsOneWidget);
    expect(find.text('查看全部动态'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('骨架到真实动态是交叉渐隐渐显，不是瞬间替换', (WidgetTester tester) async {
    final _FakeFollowStore store = _FakeFollowStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpFollow(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    store.publish(events: <FeedEvent>[event(id: 1)]);
    await tester.pump();
    expect(find.byType(FollowSkeleton), findsOneWidget, reason: '旧骨架还在淡出');
    expect(find.byType(FollowFeedItem), findsOneWidget, reason: '新动态已开始淡入');
    expect(_layerOpacity(tester, find.byType(SkeletonBone)), greaterThan(0.9));
    expect(_layerOpacity(tester, find.byType(FollowFeedItem)), lessThan(0.1));

    await tester.pump(const Duration(milliseconds: 160));
    final double skeletonOpacity = _layerOpacity(
      tester,
      find.byType(SkeletonBone),
    );
    final double feedOpacity = _layerOpacity(
      tester,
      find.byType(FollowFeedItem),
    );
    expect(skeletonOpacity, inExclusiveRange(0.05, 0.95));
    expect(feedOpacity, inExclusiveRange(0.05, 0.95));
    expect(skeletonOpacity + feedOpacity, closeTo(1, 0.05));

    await tester.pumpAndSettle();
    expect(_layerCount(tester), 1, reason: '过渡结束只剩当前层');
    expect(find.byType(FollowSkeleton), findsNothing);
    expect(find.byType(FollowFeedItem), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('过渡期两棵滚动树不同时挂到路由级 PrimaryScrollController', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final _FakeFollowStore store = _FakeFollowStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpFollow(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    store.publish(events: <FeedEvent>[event(id: 1)]);
    await tester.pump();
    expect(find.byType(FollowSkeleton), findsOneWidget);
    expect(find.byType(FollowFeedItem), findsOneWidget);

    final ScrollController primary = PrimaryScrollController.of(
      tester.element(find.byType(FollowView)),
    );
    expect(primary.hasClients, isTrue, reason: '真实列表仍按默认行为继承路由级 controller');
    expect(primary.positions.length, 1, reason: '骨架不能也继承同一个 controller');
    expect(
      () => primary.offset,
      returnsNormally,
      reason: '两个 position 会让 offset 触发 multiple scroll views 断言',
    );
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(primary.positions.length, 1);
    expect(() => primary.offset, returnsNormally);
    expect(tester.takeException(), isNull);
  });
}

/// 交叉淡化里旧/新两层当前的透明度；按内容找所属层，不依赖角色 key。
double _layerOpacity(WidgetTester tester, Finder content) {
  final Finder layer = find.ancestor(of: content.first, matching: _layerFinder);
  return tester.widget<Opacity>(layer.first).opacity;
}

int _layerCount(WidgetTester tester) =>
    tester.widgetList<Opacity>(_layerFinder).length;

Finder get _layerFinder => find.byWidgetPredicate(
  (Widget w) => w is Opacity && w.child is IgnorePointer,
);

class _FakeFollowStore extends FollowStore {
  _FakeFollowStore() : super(_dummyRepo(), loggedInProvider: () => true);

  List<FeedEvent> _events = const <FeedEvent>[];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  int loadCalls = 0;

  @override
  List<FeedEvent> get events => _events;

  @override
  List<FollowContact> get stripContacts => const <FollowContact>[];

  @override
  bool get hasFansGroup => false;

  @override
  bool get loading => _loading;

  @override
  bool get loaded => _loaded;

  @override
  String? get error => _error;

  @override
  Future<void> load() async {
    loadCalls += 1;
  }

  void publish({
    List<FeedEvent> events = const <FeedEvent>[],
    bool loading = false,
    bool loaded = true,
    String? error,
  }) {
    _events = events;
    _loading = loading;
    _loaded = loaded;
    _error = error;
    notifyListeners();
  }
}

class _FakeSessionStore extends SessionStore {
  _FakeSessionStore({this.loggedInState = true, this.restoringState = false})
    : super(_dummyRepo(), _dummyApi());

  bool loggedInState;
  bool restoringState;

  @override
  UserProfile? get profile =>
      loggedInState ? const UserProfile(uid: 100, nickname: '测试用户') : null;

  @override
  bool get loggedIn => loggedInState;

  @override
  bool get restoring => restoringState;

  @override
  bool get authUncertain => false;

  @override
  int? get uid => loggedInState ? 100 : null;

  void settle({required bool loggedIn, bool restoring = false}) {
    loggedInState = loggedIn;
    restoringState = restoring;
    notifyListeners();
  }
}

NcmRepository _dummyRepo() => NcmRepository(_dummyApi());

ApiClient _dummyApi() => ApiClient(
  dio: Dio(
    BaseOptions(baseUrl: 'http://127.0.0.1:1', validateStatus: (_) => true),
  ),
);

Widget _host(FollowStore store, SessionStore session) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<FollowStore>.value(value: store),
      ChangeNotifierProvider<SessionStore>.value(value: session),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: FollowView()),
    ),
  );
}
