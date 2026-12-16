import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/pages/search/widgets/search_history_section.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';

const List<String> _items = <String>['摄影', '秋天的银杏', '网易云音乐', '独立音乐', '每日推荐'];

Widget _host() {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 360,
          child: SearchHistorySection(
            items: _items,
            onTapItem: (_) {},
            onClear: () {},
          ),
        ),
      ),
    ),
  );
}

Finder _chipBox(String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(Container)).first;

Finder _buttonBox(IconData icon) => find
    .ancestor(of: find.byIcon(icon), matching: find.byType(Container))
    .first;

void main() {
  testWidgets('折叠按钮和单条搜索历史一样高', (WidgetTester tester) async {
    await tester.pumpWidget(_host());

    final Finder collapse = find.byIcon(Icons.keyboard_arrow_down_rounded);
    expect(collapse, findsOneWidget);
    final Size chip = tester.getSize(_chipBox('摄影'));
    final Size button = tester.getSize(
      _buttonBox(Icons.keyboard_arrow_down_rounded),
    );
    expect(button.height, chip.height);
    expect(button.width, chip.height);
  });

  testWidgets('展开后收起按钮排在最后一条历史后面且同高', (WidgetTester tester) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await tester.pump();

    final IconData up = Icons.keyboard_arrow_up_rounded;
    expect(find.byIcon(up), findsOneWidget);
    final Finder lastChip = _chipBox(_items.last);
    final Finder collapse = _buttonBox(up);
    final Rect chipRect = tester.getRect(lastChip);
    final Rect buttonRect = tester.getRect(collapse);
    expect(buttonRect.height, chipRect.height);
    expect(buttonRect.left, greaterThan(chipRect.right));
    expect(buttonRect.top, chipRect.top);
  });
}
