import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/components/skeleton.dart';
import 'package:neteasy_flutter/pages/profile/profile_view.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_playlist_row.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_list_tools.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_skeleton.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_top_bar.dart';
import 'package:neteasy_flutter/stores/profile_store.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';
import 'package:neteasy_flutter/viewmodels/playlist.dart';
import 'package:neteasy_flutter/viewmodels/profile_summary.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';
import 'package:provider/provider.dart';

/// 「我的」页冷启动 / 首次加载：固定组件先出真实 UI，动态区铺骨架，不整页转圈。
void main() {
  const UserProfile user = UserProfile(uid: 100, nickname: '测试用户');

  ProfileSummary summary({int total = 200}) {
    return ProfileSummary(
      user: user,
      createdPlaylists: 120,
      collectedPlaylists: 80,
      playlists: <Playlist>[
        for (int i = 0; i < total; i += 1)
          Playlist(
            id: i + 1,
            name: '歌单 $i',
            coverUrl: '',
            creatorId: i < 120 ? 100 : 0,
            subscribed: i >= 120,
          ),
      ],
    );
  }

  Future<void> pumpProfile(
    WidgetTester tester, {
    required _FakeProfileStore store,
    required _FakeSessionStore session,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = const Size(1220, 2712);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(store, session, theme: theme));
    await tester.pump();
  }

  testWidgets('恢复登录态时先铺骨架：固定组件可见，不再整页转圈', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: false,
      restoringState: true,
    );
    await pumpProfile(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(Shimmer), findsWidgets);
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(find.text('+ 添加状态'), findsOneWidget);
    for (final String label in <String>[
      '最近',
      '本地',
      '网盘',
      '云贝',
      '音乐',
      '播客',
      '笔记',
      '近期',
      '创建',
      '收藏',
    ]) {
      expect(find.text(label), findsOneWidget, reason: '$label 是固定组件，应先展示');
    }
    expect(find.byType(ProfilePlaylistRow), findsNothing);
    expect(find.text('测试用户'), findsNothing, reason: '用户资料还没回来，不编造昵称');

    // 滚到底：固定操作行和听歌排行标题也照常显示，动态封面/计数仍是骨块。
    final ScrollableState inner = _verticalScrollables(tester).last;
    inner.position.jumpTo(inner.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('新建歌单'), findsOneWidget);
    expect(find.text('导入外部歌单'), findsOneWidget);
    expect(find.text('听歌排行'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 骨架滚到半截：外层（头部折叠）和内层列表都有偏移，真实页要原样接住。
    final List<NestedScrollViewState> before = _nestedStates(tester);
    expect(before, hasLength(1));
    final NestedScrollViewState skeletonView = before.single;
    final double skeletonOuter = skeletonView.outerController.offset;
    final double skeletonInner = skeletonView.innerController.offset;
    expect(skeletonOuter, greaterThan(100), reason: '外层已经滚离顶部');
    expect(skeletonInner, greaterThan(0), reason: '内层列表也滚了一段');

    // 骨架滚到底后恢复完成、真实数据到达：平滑替换为真实列表，不残留骨块。
    session.settle(loggedIn: true);
    store.publish(summary());
    await tester.pump();

    // 过渡首帧：两棵 NestedScrollView 同时挂载；骨架 State 必须还是原来那一棵，
    // 真实页的外层 + 内层都要从骨架的偏移起步，顶栏仍按原位折叠（不能回顶闪一下）。
    final List<NestedScrollViewState> during = _nestedStates(tester);
    expect(during, hasLength(2), reason: '过渡期骨架与真实页同时挂载');
    expect(
      identical(during.first, skeletonView),
      isTrue,
      reason: '骨架 State 不能被重建',
    );
    expect(during.first.outerController.offset, closeTo(skeletonOuter, 0.01));
    expect(during.first.innerController.offset, closeTo(skeletonInner, 0.01));
    expect(
      during.last.outerController.offset,
      closeTo(skeletonOuter, 0.01),
      reason: '真实页外层要接住骨架的偏移',
    );
    expect(
      during.last.innerController.offset,
      closeTo(skeletonInner, 0.01),
      reason: '真实页内层列表也要接住，不能回到列表顶部',
    );
    expect(
      tester.widget<ProfileTopBar>(find.byType(ProfileTopBar)).collapsed,
      isTrue,
      reason: '过渡首帧顶栏仍按原偏移折叠，不能回顶',
    );

    await tester.pumpAndSettle();
    expect(find.byType(SkeletonBone), findsNothing);
    expect(find.byType(ProfilePlaylistRow), findsWidgets);
    expect(_nestedStates(tester), hasLength(1));
    expect(
      _nestedStates(tester).single.innerController.offset,
      closeTo(skeletonInner, 0.01),
      reason: '过渡完成后仍停在原位置',
    );
    expect(
      tester.widget<ProfileTopBar>(find.byType(ProfileTopBar)).collapsed,
      isTrue,
    );
    expect(
      find.text('+ 添加状态'),
      findsNothing,
      reason: '滚离顶部后顶栏要真正切到折叠态，不能还停在骨架期的展开态',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('已登录首次加载也走骨架，数据到达后切成真实歌单页', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpProfile(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(find.byType(ProfilePlaylistRow), findsNothing);
    expect(find.text('测试用户'), findsNothing);
    expect(find.text('收藏'), findsOneWidget);

    store.publish(summary());
    await tester.pumpAndSettle();

    expect(find.byType(SkeletonBone), findsNothing);
    expect(find.text('测试用户'), findsWidgets);
    expect(find.text('歌单 0'), findsOneWidget);
    expect(find.byType(ProfilePlaylistRow), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('骨架到真实歌单是交叉渐隐渐显，不是瞬间替换', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpProfile(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(find.byType(ProfilePlaylistRow), findsNothing);

    store.publish(summary());
    await tester.pump();
    expect(find.byType(SkeletonBone), findsWidgets, reason: '旧骨架还在淡出');
    expect(find.byType(ProfilePlaylistRow), findsWidgets, reason: '新歌单已开始淡入');
    expect(find.text('测试用户'), findsWidgets);
    expect(_layerOpacity(tester, find.byType(SkeletonBone)), greaterThan(0.9));
    expect(
      _layerOpacity(tester, find.byType(ProfilePlaylistRow)),
      lessThan(0.1),
    );
    // 过渡期两棵 NestedScrollView 同时挂载，各自用独立 controller / handle，不能报错。
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 160));
    final double skeletonOpacity = _layerOpacity(
      tester,
      find.byType(SkeletonBone),
    );
    final double realOpacity = _layerOpacity(
      tester,
      find.byType(ProfilePlaylistRow),
    );
    expect(skeletonOpacity, inExclusiveRange(0.05, 0.95));
    expect(realOpacity, inExclusiveRange(0.05, 0.95));
    expect(skeletonOpacity + realOpacity, closeTo(1, 0.05));
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(_layerCount(tester), 1, reason: '过渡结束只剩当前层');
    expect(find.byType(SkeletonBone), findsNothing);
    expect(find.byType(ProfilePlaylistRow), findsWidgets);
    expect(find.text('测试用户'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('骨架期点收藏，数据到达后仍直接停在收藏页', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpProfile(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('收藏'));
    await tester.pump();
    expect(find.byType(SkeletonBone), findsWidgets, reason: '数据未到仍是骨架');

    store.publish(summary());
    await tester.pumpAndSettle();

    final PageView pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(2, 0.01));
    expect(find.text('歌单 120'), findsOneWidget);
    expect(find.text('歌单 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('真实页淡出回骨架时选小标签：旧 PageView 不被驱动，数据回来仍停在选中项', (
    WidgetTester tester,
  ) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpProfile(tester, store: store, session: session);
    store.publish(summary());
    await tester.pumpAndSettle();
    expect(find.text('歌单 0'), findsOneWidget);

    // 真实页先滚一段，再进入「恢复登录态」：真实页淡出、骨架淡入，旧 PageView 还在树上。
    final ScrollableState realInner = _verticalScrollables(tester).last;
    realInner.position.jumpTo(300);
    await tester.pump();
    final List<NestedScrollViewState> before = _nestedStates(tester);
    expect(before, hasLength(1));
    final NestedScrollViewState realView = before.single;
    final double realOuter = realView.outerController.offset;
    final double realInnerOffset = realView.innerController.offset;
    expect(realOuter, greaterThan(100));
    expect(realInnerOffset, greaterThan(0));

    session.settle(loggedIn: false, restoring: true);
    await tester.pump();
    final List<NestedScrollViewState> during = _nestedStates(tester);
    expect(during, hasLength(2));
    expect(
      identical(during.first, realView),
      isTrue,
      reason: '淡出的真实页 State 不能重建',
    );
    expect(
      during.last.outerController.offset,
      closeTo(realOuter, 0.01),
      reason: '反方向切换：骨架外层也要接住真实页偏移',
    );
    final double skeletonInnerMax =
        during.last.innerController.positions.single.maxScrollExtent;
    expect(
      during.last.innerController.offset,
      closeTo(
        realInnerOffset < skeletonInnerMax ? realInnerOffset : skeletonInnerMax,
        0.01,
      ),
      reason: '反方向切换：骨架内层接住真实页偏移（超出骨架可滚范围时夹到骨架底部）',
    );
    expect(
      tester.widget<ProfileTopBar>(find.byType(ProfileTopBar)).collapsed,
      isFalse,
      reason: '骨架还没有用户资料，不走折叠态；但背景仍按交接后的偏移平移',
    );

    // 骨架淡入时点「收藏」：不能把动画打到正在退场的旧 PageView 上。
    await tester.tap(
      find.descendant(
        of: find.byType(ProfileSkeletonScroll),
        matching: find.text('收藏'),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widgetList<ProfileListTools>(find.byType(ProfileListTools))
          .last
          .selected,
      2,
      reason: '骨架上的「收藏」选中态要立即跟上',
    );

    session.settle(loggedIn: true);
    store.publish(summary());
    await tester.pumpAndSettle();

    final PageView pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(2, 0.01));
    expect(find.text('歌单 120'), findsOneWidget);
    expect(find.text('+ 添加状态'), findsNothing, reason: '回到真实页后顶栏应处于折叠态');
    expect(tester.takeException(), isNull);
  });

  testWidgets('真实页切到收藏后进入恢复态，数据回来仍停在收藏页', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: true,
      restoringState: false,
    );
    await pumpProfile(tester, store: store, session: session);
    store.publish(summary());
    await tester.pumpAndSettle();

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      closeTo(2, 0.01),
    );

    // 切账号恢复中：PageView 随真实页一起卸载，期间不再点小标签。
    session.settle(loggedIn: false, restoring: true);
    await tester.pump();
    // 骨架在扫光，不能用 pumpAndSettle；400ms 足够走完 320ms 过渡。
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PageView), findsNothing);
    expect(find.byType(SkeletonBone), findsWidgets);

    session.settle(loggedIn: true);
    store.publish(summary());
    await tester.pumpAndSettle();

    final PageView pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(2, 0.01), reason: '回来仍停在收藏页');
    expect(find.text('歌单 120'), findsOneWidget);
    expect(find.text('歌单 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('骨架期切到播客显示固定空态，切回音乐后照常加载', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: false,
      restoringState: true,
    );
    await pumpProfile(tester, store: store, session: session);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('播客'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('播客 / 笔记暂未支持'), findsOneWidget);
    expect(find.byType(ProfilePlaylistRow), findsNothing);

    session.settle(loggedIn: true);
    store.publish(summary());
    await tester.pumpAndSettle();
    expect(find.text('播客 / 笔记暂未支持'), findsOneWidget);

    await tester.tap(find.text('音乐'));
    await tester.pumpAndSettle();
    expect(find.text('测试用户'), findsWidgets);
    expect(find.text('歌单 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('骨架在深色主题下同样不溢出', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore();
    final _FakeSessionStore session = _FakeSessionStore(
      loggedInState: false,
      restoringState: true,
    );
    await pumpProfile(
      tester,
      store: store,
      session: session,
      theme: AppTheme.dark(),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SkeletonBone), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

Iterable<ScrollableState> _verticalScrollables(WidgetTester tester) =>
    tester.stateList<ScrollableState>(
      find.byWidgetPredicate(
        (Widget w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );

List<NestedScrollViewState> _nestedStates(WidgetTester tester) => tester
    .stateList<NestedScrollViewState>(find.byType(NestedScrollView))
    .toList(growable: false);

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

class _FakeProfileStore extends ProfileStore {
  _FakeProfileStore({ProfileSummary? data})
    : _snapshot = data,
      super(_dummyRepo());

  ProfileSummary? _snapshot;
  String? errorText;
  int loadCalls = 0;

  @override
  ProfileSummary? get data => _snapshot;

  @override
  bool get loading => _snapshot == null && errorText == null;

  @override
  String? get error => errorText;

  @override
  Future<void> load() async {
    loadCalls += 1;
  }

  void publish(ProfileSummary value) {
    _snapshot = value;
    errorText = null;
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

Widget _host(ProfileStore store, SessionStore session, {ThemeData? theme}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ProfileStore>.value(value: store),
      ChangeNotifierProvider<SessionStore>.value(value: session),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: const Scaffold(body: ProfileView()),
    ),
  );
}
