import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/pages/profile/profile_view.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_playlist_row.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_tab_bar.dart';
import 'package:neteasy_flutter/stores/profile_store.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';
import 'package:neteasy_flutter/viewmodels/playlist.dart';
import 'package:neteasy_flutter/viewmodels/profile_summary.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';
import 'package:provider/provider.dart';

/// 「我的」页歌单懒加载：只挂视口附近的行，切小标签 / 横向翻页 / 下拉刷新仍正常。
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
  }) async {
    tester.view.physicalSize = const Size(1220, 2712);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(store, session));
    await tester.pump();
  }

  testWidgets('200 个歌单时只构建视口附近的行，滚到底能看到最后一条', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    expect(tester.takeException(), isNull);
    expect(find.text('测试用户'), findsWidgets);
    expect(find.text('歌单 0'), findsOneWidget);
    final Finder firstRow = find.byType(ProfilePlaylistRow).first;
    // 顶栏 56 + 头部 318 + 圆角 7 + 吸顶标签栏 97 = 478
    expect(tester.getTopLeft(firstRow).dy, closeTo(478, 2));
    expect(tester.getSize(firstRow).height, AppTheme.listRowHeight);
    final int initialRows = find.byType(ProfilePlaylistRow).evaluate().length;
    expect(initialRows, greaterThan(0));
    expect(initialRows, lessThan(40));
    expect(find.text('歌单 199'), findsNothing);

    // 内层纵向列表直接跳到末尾，验证 SliverFixedExtentList 会换一批行。
    final ScrollableState inner = _verticalScrollables(tester).last;
    inner.position.jumpTo(inner.position.maxScrollExtent);
    await tester.pump();

    expect(find.text('歌单 199'), findsOneWidget);
    expect(find.text('歌单 0'), findsNothing);
    expect(find.byType(ProfilePlaylistRow).evaluate().length, lessThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('切到收藏 / 创建小标签与横向翻页都还是懒列表', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('歌单 120'), findsOneWidget);
    expect(find.text('歌单 0'), findsNothing);
    expect(find.byType(ProfilePlaylistRow).evaluate().length, lessThan(40));
    PageView pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(2, 0.01));

    // 从收藏往右滑回创建（仍走 PageView 的横向手势，不从中间换布局）。
    await tester.fling(find.byType(PageView), const Offset(320, 0), 1200);
    await tester.pumpAndSettle();
    pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(1, 0.01));
    expect(find.text('歌单 0'), findsOneWidget);
    expect(find.text('歌单 120'), findsNothing);
    expect(find.byType(ProfilePlaylistRow).evaluate().length, lessThan(40));

    await tester.tap(find.text('近期'));
    await tester.pumpAndSettle();
    expect(find.text('歌单 199'), findsNothing);
    expect(find.byType(ProfilePlaylistRow).evaluate().length, lessThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('滚动后吸顶标签栏仍留在顶栏下方，切到播客再回音乐回到顶部', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    // 手指在列表上往上拖：NestedScrollView 先把头部滚走，再滚内层歌单。
    await tester.dragFrom(const Offset(200, 600), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.byType(ProfileTabBar)).dy,
      closeTo(56, 2),
      reason: '滚过头部后标签栏要钉在顶栏下面',
    );
    expect(find.text('歌单 0'), findsNothing);

    await tester.tap(find.text('播客'));
    await tester.pumpAndSettle();
    expect(find.text('播客 / 笔记暂未支持'), findsOneWidget);
    expect(find.byType(PageView), findsNothing);

    await tester.tap(find.text('音乐'));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('歌单 0'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(ProfilePlaylistRow).first).dy,
      closeTo(478, 2),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('选着收藏切去播客再回音乐，仍停在收藏页并从顶部开始', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('歌单 120'), findsOneWidget);

    await tester.tap(find.text('播客'));
    await tester.pumpAndSettle();
    expect(find.text('播客 / 笔记暂未支持'), findsOneWidget);

    await tester.tap(find.text('音乐'));
    await tester.pumpAndSettle();
    final PageView pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.page, closeTo(2, 0.01));
    expect(find.text('歌单 120'), findsOneWidget);
    expect(find.text('歌单 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('三页歌单各自记住滚动位置，横向切换后回来不跳回顶部', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    final ScrollableState recent = _verticalScrollables(tester).last;
    recent.position.jumpTo(2000);
    await tester.pumpAndSettle();

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('歌单 120'), findsOneWidget);
    final ScrollableState collected = _verticalScrollables(tester).last;
    expect(collected.position.pixels, 0);

    await tester.tap(find.text('近期'));
    await tester.pumpAndSettle();
    final ScrollableState restored = _verticalScrollables(tester).last;
    expect(restored.position.pixels, closeTo(2000, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('下拉刷新仍由外层滚动触发一次 load', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);
    expect(store.loadCalls, 1, reason: '首帧后挂载拉一次');

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 600),
    );
    await gesture.moveBy(const Offset(0, 150));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 150));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.loadCalls, 2, reason: '下拉越过阈值松手刷新一次');
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('嵌套列表下拉时内容跟手下移，回拉取消不触发刷新', (WidgetTester tester) async {
    final _FakeProfileStore store = _FakeProfileStore(summary());
    final _FakeSessionStore session = _FakeSessionStore();
    await pumpProfile(tester, store: store, session: session);

    final double beforePull = tester
        .getTopLeft(find.byType(ProfilePlaylistRow).first)
        .dy;
    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 600),
    );
    await gesture.moveBy(const Offset(0, 150));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 150));
    await tester.pump();
    expect(
      tester.getTopLeft(find.byType(ProfilePlaylistRow).first).dy,
      greaterThan(beforePull + 50),
      reason: '下拉时内容要跟着手指下移',
    );
    expect(find.text('歌单 0'), findsOneWidget);

    // 没松手就拉回去，松手后不应刷新
    await gesture.moveBy(const Offset(0, -360));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(store.loadCalls, 1, reason: '回拉取消后不应触发刷新');
    expect(tester.takeException(), isNull);
  });
}

Iterable<ScrollableState> _verticalScrollables(WidgetTester tester) =>
    tester.stateList<ScrollableState>(
      find.byWidgetPredicate(
        (Widget w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );

class _FakeProfileStore extends ProfileStore {
  _FakeProfileStore(this._summary) : super(_dummyRepo());

  final ProfileSummary _summary;
  int loadCalls = 0;

  @override
  ProfileSummary? get data => _summary;

  @override
  bool get loading => false;

  @override
  String? get error => null;

  @override
  Future<void> load() async {
    loadCalls += 1;
  }
}

class _FakeSessionStore extends SessionStore {
  _FakeSessionStore() : super(_dummyRepo(), _dummyApi());

  @override
  UserProfile get profile => const UserProfile(uid: 100, nickname: '测试用户');

  @override
  bool get loggedIn => true;

  @override
  bool get restoring => false;

  @override
  bool get authUncertain => false;

  @override
  int? get uid => 100;
}

NcmRepository _dummyRepo() => NcmRepository(_dummyApi());

ApiClient _dummyApi() => ApiClient(
  dio: Dio(
    BaseOptions(baseUrl: 'http://127.0.0.1:1', validateStatus: (_) => true),
  ),
);

Widget _host(ProfileStore store, SessionStore session) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ProfileStore>.value(value: store),
      ChangeNotifierProvider<SessionStore>.value(value: session),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: ProfileView()),
    ),
  );
}
