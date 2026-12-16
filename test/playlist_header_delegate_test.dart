import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/constants/app_constants.dart';
import 'package:neteasy_flutter/pages/playlist/widgets/playlist_header_delegate.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';

/// 歌单头部「分享 / 评论 / 收藏」三颗胶囊的收藏态。
///
/// 已收藏时图标换成对勾；「我喜欢的音乐」不能收藏，整颗按钮按官方截图压到半透明。
void main() {
  Future<void> pumpHeader(
    WidgetTester tester, {
    required bool subscribed,
    required bool likedMusic,
    required VoidCallback onCollect,
    int? shareCount,
    int? commentCount,
    int? subscribedCount,
    TextScaler? textScaler,
  }) async {
    final ValueNotifier<double> pullDown = ValueNotifier<double>(0);
    addTearDown(pullDown.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (BuildContext context, Widget? child) {
          final MediaQueryData media = MediaQuery.of(context);
          return MediaQuery(
            data: textScaler == null
                ? media
                : media.copyWith(textScaler: textScaler),
            child: child!,
          );
        },
        home: Scaffold(
          body: CustomScrollView(
            slivers: <Widget>[
              SliverPersistentHeader(
                pinned: true,
                delegate: PlaylistHeaderDelegate(
                  statusBarHeight: 24,
                  coverUrl: '',
                  likedMusic: likedMusic,
                  subscribed: subscribed,
                  themeColor: null,
                  title: '测试歌单',
                  creatorName: '作者',
                  creatorAvatarUrl: '',
                  description: '',
                  playCount: 0,
                  tag: '',
                  shareCount: shareCount,
                  commentCount: commentCount,
                  subscribedCount: subscribedCount,
                  subtitle: '3首',
                  onBack: () {},
                  onSearch: () {},
                  onMore: () {},
                  onShare: () {},
                  onComment: () {},
                  onCollect: onCollect,
                  onDescription: () {},
                  onPlayAll: () {},
                  onFilter: () {},
                  onDownload: () {},
                  onMultiSelect: () {},
                  pullDown: pullDown,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 400)),
            ],
          ),
        ),
      ),
    );
  }

  Finder svgAsset(String asset) => find.byWidgetPredicate(
    (Widget widget) =>
        widget is SvgPicture && '${widget.bytesLoader}'.contains(asset),
  );

  testWidgets('已收藏的歌单：收藏胶囊显示对勾图标且仍可点击', (WidgetTester tester) async {
    int collects = 0;
    await pumpHeader(
      tester,
      subscribed: true,
      likedMusic: false,
      onCollect: () => collects += 1,
    );

    final Finder collectedIcon = svgAsset(AppConstants.playlistCollectedIcon);
    expect(collectedIcon, findsOneWidget);
    expect(svgAsset(AppConstants.playlistCollectIcon), findsNothing);

    await tester.tap(collectedIcon);
    await tester.pump();
    expect(collects, 1);
  });

  testWidgets('未收藏的歌单：收藏胶囊显示加号图标', (WidgetTester tester) async {
    int collects = 0;
    await pumpHeader(
      tester,
      subscribed: false,
      likedMusic: false,
      onCollect: () => collects += 1,
    );

    final Finder collectIcon = svgAsset(AppConstants.playlistCollectIcon);
    expect(collectIcon, findsOneWidget);
    expect(svgAsset(AppConstants.playlistCollectedIcon), findsNothing);

    await tester.tap(collectIcon);
    await tester.pump();
    expect(collects, 1);
  });

  testWidgets('收藏数显示完整数字，不缩写成万', (WidgetTester tester) async {
    await pumpHeader(
      tester,
      subscribed: true,
      likedMusic: false,
      shareCount: 94212,
      subscribedCount: 94212,
      onCollect: () {},
    );

    expect(find.text('94212'), findsOneWidget);
    expect(find.text('9.4万'), findsOneWidget);
  });

  testWidgets('收藏数位数很多且系统字体放大：胶囊不溢出，完整数字仍保留', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpHeader(
      tester,
      subscribed: true,
      likedMusic: false,
      shareCount: 94212,
      subscribedCount: 94212345,
      onCollect: () {},
      textScaler: const TextScaler.linear(1.3),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('94212345'), findsOneWidget);
  });

  testWidgets('我喜欢的音乐：收藏胶囊整颗置灰且不可点击', (WidgetTester tester) async {
    int collects = 0;
    await pumpHeader(
      tester,
      subscribed: false,
      likedMusic: true,
      onCollect: () => collects += 1,
    );

    expect(svgAsset(AppConstants.playlistCollectIcon), findsOneWidget);
    expect(svgAsset(AppConstants.playlistCollectedIcon), findsNothing);

    final Finder label = find.text('收藏');
    expect(label, findsOneWidget);
    final Iterable<Opacity> layers = tester.widgetList<Opacity>(
      find.ancestor(of: label, matching: find.byType(Opacity)),
    );
    expect(layers, hasLength(1));
    expect(layers.single.opacity, AppTheme.disabledOpacity);

    await tester.tap(label);
    await tester.pump();
    expect(collects, 0);
  });
}
