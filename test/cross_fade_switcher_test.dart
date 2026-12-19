import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/components/cross_fade_switcher.dart';

void main() {
  Widget host({required Widget child, bool reduceMotion = false}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduceMotion,
          reduceMotion: reduceMotion,
        ),
        child: Scaffold(body: CrossFadeSwitcher(child: child)),
      ),
    );
  }

  Widget box(String key, String text) => SizedBox(
    key: ValueKey<String>(key),
    width: 120,
    height: 48,
    child: Text(text),
  );

  double opacityOf(WidgetTester tester, Finder target) {
    final Opacity opacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: target,
            matching: find.byWidgetPredicate(
              (Widget w) => w is Opacity && w.child is IgnorePointer,
            ),
          )
          .first,
    );
    return opacity.opacity;
  }

  testWidgets('切换时新旧内容交叉淡入淡出，结束后只留新内容', (WidgetTester tester) async {
    await tester.pumpWidget(host(child: box('old', '骨架')));
    expect(find.text('骨架'), findsOneWidget);

    await tester.pumpWidget(host(child: box('new', '真实')));
    await tester.pump();
    expect(find.text('骨架'), findsOneWidget, reason: '刚开始过渡时旧内容还在淡出');
    expect(find.text('真实'), findsOneWidget, reason: '新内容已挂载并开始淡入');
    expect(opacityOf(tester, find.text('骨架')), greaterThan(0.9));
    expect(opacityOf(tester, find.text('真实')), lessThan(0.1));

    await tester.pump(const Duration(milliseconds: 160));
    final double oldOpacity = opacityOf(tester, find.text('骨架'));
    final double newOpacity = opacityOf(tester, find.text('真实'));
    expect(oldOpacity, inExclusiveRange(0.05, 0.95));
    expect(newOpacity, inExclusiveRange(0.05, 0.95));
    expect(oldOpacity + newOpacity, closeTo(1, 0.05));

    await tester.pumpAndSettle();
    expect(find.text('骨架'), findsNothing);
    expect(find.text('真实'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('开启减少动态效果时直接换内容，不播放过渡', (WidgetTester tester) async {
    await tester.pumpWidget(host(child: box('old', '骨架'), reduceMotion: true));
    await tester.pumpWidget(host(child: box('new', '真实'), reduceMotion: true));
    await tester.pump();
    expect(find.text('骨架'), findsNothing);
    expect(find.text('真实'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('同类型同 key 的内容刷新就地更新，不触发过渡', (WidgetTester tester) async {
    await tester.pumpWidget(host(child: box('same', '旧标题')));
    await tester.pumpWidget(host(child: box('same', '新标题')));
    await tester.pump();
    expect(find.text('旧标题'), findsNothing);
    expect(find.text('新标题'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('默认过渡时长 320ms：300ms 时旧层还在，跑满后才卸掉', (WidgetTester tester) async {
    expect(
      CrossFadeSwitcher.defaultDuration,
      const Duration(milliseconds: 320),
    );
    await tester.pumpWidget(host(child: box('old', '骨架')));
    await tester.pumpWidget(host(child: box('new', '真实')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('骨架'), findsOneWidget);
    expect(find.text('真实'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('骨架'), findsNothing);
    expect(find.text('真实'), findsOneWidget);
  });

  testWidgets('换层时淡出层不被重建：State 与滚动位置保留，不会回到初始值', (WidgetTester tester) async {
    int oldInits = 0;
    int newInits = 0;
    await tester.pumpWidget(
      host(
        child: _Probe(
          key: const ValueKey<String>('probe-old'),
          label: '骨架',
          onInit: () => oldInits += 1,
        ),
      ),
    );
    await tester.tap(find.text('骨架:0'));
    await tester.pump();
    expect(find.text('骨架:1'), findsOneWidget);
    expect(oldInits, 1);

    await tester.pumpWidget(
      host(
        child: _Probe(
          key: const ValueKey<String>('probe-new'),
          label: '真实',
          onInit: () => newInits += 1,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('骨架:1'), findsOneWidget, reason: '淡出层不能重建成初始计数');
    expect(oldInits, 1, reason: '旧层不能重新 initState');
    expect(newInits, 1);
    expect(find.text('真实:0'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 160));
    expect(find.text('骨架:1'), findsOneWidget);
    expect(oldInits, 1);

    await tester.pumpAndSettle();
    expect(find.text('骨架:1'), findsNothing);
    expect(find.text('真实:0'), findsOneWidget);
    expect(newInits, 1);
    expect(tester.takeException(), isNull);
  });
}

/// 有状态探针：被重建时计数会归零、onInit 会再次触发。
class _Probe extends StatefulWidget {
  const _Probe({super.key, required this.label, required this.onInit});

  final String label;
  final VoidCallback onInit;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  int _taps = 0;

  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => setState(() => _taps += 1),
      child: Text('${widget.label}:$_taps'),
    );
  }
}
