import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/components/mini_player/mini_player_title.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';

/// 跑马灯的行为来自官方录屏逐帧量测：先停 1.25s，再匀速 30dp/s 往左走。
/// 这里钉住三件事：放得下不动、溢出后先停再动、换歌复位到开头。
const String _title = '新年快乐';
const String _artist = '好妹妹乐队/陈粒/粒粒/焦迈奇';

MediaItem _item({String title = _title, String artist = _artist}) {
  return MediaItem(id: '1', title: title, artist: artist);
}

Widget _host(MediaItem item, {double width = 140}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          height: 44,
          child: MiniPlayerTitle(item: item, colors: AppColors.light),
        ),
      ),
    ),
  );
}

/// 取当前水平位移（正数 = 已向左滚出的距离）
double _shift(WidgetTester tester) {
  final Transform transform = tester.widget<Transform>(
    find.descendant(
      of: find.byType(OverflowBox),
      matching: find.byType(Transform),
    ),
  );
  return -transform.transform.getTranslation().x;
}

void main() {
  testWidgets('放得下就不滚，也不铺两份', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_item(title: '晴天', artist: '周杰伦')));

    expect(find.byType(OverflowBox), findsNothing);
    expect(find.byType(RichText), findsOneWidget);
  });

  testWidgets('溢出后先停 1.25s 再匀速左移，且铺两份首尾相接', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_item()));

    expect(find.byType(OverflowBox), findsOneWidget);
    // 两份文本：靠第二份接上第一份，循环处才不会跳回
    expect(
      find.descendant(
        of: find.byType(OverflowBox),
        matching: find.byType(RichText),
      ),
      findsNWidgets(2),
    );
    expect(_shift(tester), 0);

    await tester.pump(const Duration(milliseconds: 1200));
    expect(_shift(tester), 0, reason: '1.2s 内必须停在开头');

    await tester.pump(const Duration(milliseconds: 400));
    expect(_shift(tester), greaterThan(0), reason: '1.6s 后应该已经动起来');
  });

  testWidgets('换歌复位到开头并重新停顿', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_item()));
    await tester.pump(const Duration(milliseconds: 2000));
    expect(_shift(tester), greaterThan(0));

    await tester.pumpWidget(_host(_item(title: '遥远的她', artist: '张学友/陈奕迅')));
    await tester.pump();

    expect(_shift(tester), 0, reason: '换歌不能接着上一首的进度走');
  });

  test('左侧渐隐随位移长出来，不用开/关判断', () {
    expect(MiniPlayerTitle.leftFadeWidth(0, 250), 0, reason: '停着不能淡');
    expect(
      MiniPlayerTitle.leftFadeWidth(4, 250),
      4,
      reason: '刚开始滚时只有这么宽，第一个字不会被整块压暗',
    );
    expect(MiniPlayerTitle.leftFadeWidth(40, 250), MiniPlayerTitle.fade);
    expect(
      MiniPlayerTitle.leftFadeWidth(250, 250),
      0,
      reason: '第一份尾巴出完就撤掉，否则回到起点会闪一下',
    );
    expect(
      MiniPlayerTitle.leftFadeWidth(300, 250),
      0,
      reason: '间隔区里没有字被裁，不该有渐隐',
    );
  });
}
