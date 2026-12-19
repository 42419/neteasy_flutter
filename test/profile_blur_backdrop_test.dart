import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/components/cover_image.dart';
import 'package:neteasy_flutter/pages/profile/widgets/profile_blur_backdrop.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';

/// 我的页头部背景：骨架期只有底色，头像数据到达后模糊头像要在 320ms 内淡入，
/// 不能和内容区的交叉淡入不同步、突然换一整块颜色。
void main() {
  const String avatar = 'https://p3.music.126.net/avatar.jpg';
  const ValueKey<String> layerKey = ValueKey<String>('profile-backdrop-avatar');

  Widget host({required String avatarUrl, bool reduceMotion = false}) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (BuildContext context) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              reduceMotion: reduceMotion,
            ),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 406,
                  height: ProfileBlurBackdrop.height,
                  child: ProfileBlurBackdrop(avatarUrl: avatarUrl),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  double layerOpacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find.descendant(
          of: find.byKey(layerKey),
          matching: find.byType(FadeTransition),
        ),
      )
      .opacity
      .value;

  testWidgets('数据到达后模糊头像按 320ms 淡入，和内容交叉淡入同时收尾', (WidgetTester tester) async {
    await tester.pumpWidget(host(avatarUrl: ''));
    expect(tester.widget<AnimatedOpacity>(find.byKey(layerKey)).opacity, 0);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.byType(CoverImage), findsNothing);

    await tester.pumpWidget(host(avatarUrl: avatar));
    await tester.pump();
    final AnimatedOpacity layer = tester.widget<AnimatedOpacity>(
      find.byKey(layerKey),
    );
    expect(layer.opacity, 1);
    expect(layer.duration, const Duration(milliseconds: 320));
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byType(CoverImage), findsOneWidget);
    expect(
      tester.widget<CoverImage>(find.byType(CoverImage)).fadeInDuration,
      const Duration(milliseconds: 320),
      reason: '头像图晚到时也要按同一时长淡入',
    );
    expect(layerOpacity(tester), lessThan(0.1), reason: '刚切数据时背景还是底色');

    await tester.pump(const Duration(milliseconds: 160));
    final double mid = layerOpacity(tester);
    expect(mid, inExclusiveRange(0.2, 0.9), reason: '中间帧应是半透明过渡');

    await tester.pumpAndSettle();
    expect(layerOpacity(tester), closeTo(1, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('开启减少动态效果时不播背景淡入', (WidgetTester tester) async {
    await tester.pumpWidget(host(avatarUrl: '', reduceMotion: true));
    await tester.pumpWidget(host(avatarUrl: avatar, reduceMotion: true));
    await tester.pump();
    final AnimatedOpacity layer = tester.widget<AnimatedOpacity>(
      find.byKey(layerKey),
    );
    expect(layer.duration, Duration.zero);
    expect(
      tester.widget<CoverImage>(find.byType(CoverImage)).fadeInDuration,
      Duration.zero,
    );
    expect(layerOpacity(tester), 1);
    expect(tester.takeException(), isNull);
  });
}
