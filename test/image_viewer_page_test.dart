import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/pages/follow/image_viewer_page.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';
import 'package:neteasy_flutter/viewmodels/feed_event.dart';

FeedEvent _event({List<FeedPic> pics = const <FeedPic>[]}) {
  return FeedEvent(
    id: 1,
    type: FeedEvent.typeText,
    timeMs: DateTime(2026, 12, 14, 12).millisecondsSinceEpoch,
    user: const FeedUser(uid: 1, nickname: '云音乐VIP', vipLevel: 7, svip: true),
    title: '咪也是拿到大芒果了😆',
    pics: pics,
  );
}

Widget _host(FeedEvent event, {int initialIndex = 0}) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: ImageViewerPage(event: event, initialIndex: initialIndex),
  );
}

void main() {
  testWidgets('大图页：无图不崩，底栏显示标题与分享', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_event()));
    expect(find.text('咪也是拿到大芒果了😆'), findsOneWidget);
    expect(find.text('分享'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('地址为空时给出可点重试提示，原图按钮可见', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        _event(
          pics: const <FeedPic>[FeedPic(url: '', originUrl: '')],
        ),
      ),
    );
    expect(find.text('图片加载失败，点击重试'), findsOneWidget);
    expect(find.text('原图'), findsOneWidget);
    await tester.tap(find.text('原图'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
