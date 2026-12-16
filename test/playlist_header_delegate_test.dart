import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/constants/app_constants.dart';
import 'package:neteasy_flutter/pages/playlist/widgets/playlist_header_delegate.dart';

/// 歌单头部「分享 / 评论 / 收藏」三颗胶囊的收藏态。
///
/// 已收藏时图标换成对勾。
void main() {
  Future<void> pumpHeader(
    WidgetTester tester, {
    required bool subscribed,
    required bool likedMusic,
    required VoidCallback onCollect,
    int? shareCount,
    int? commentCount,
    int? subscribedCount,
  }) async {
    final ValueNotifier<double> pullDown = ValueNotifier<double>(0);
    addTearDown(pullDown.dispose);
    await tester.pumpWidget(
      MaterialApp(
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
}
