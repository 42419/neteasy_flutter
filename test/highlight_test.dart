import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/utils/highlight.dart';
import 'package:neteasy_flutter/viewmodels/search.dart';

/// 把片段摊平成 `[命中]` 的文字，断言起来一目了然
String flat(List<HighlightSpan> spans) =>
    spans.map((s) => s.highlighted ? '[${s.text}]' : s.text).join();

void main() {
  test('命中的部分标出来，前后的文字保留', () {
    expect(
      flat(splitHighlight('我窒息在你的心海海海', <String>['海海海'])),
      '我窒息在你的心[海海海]',
    );
  });

  test('多处命中', () {
    expect(
      flat(splitHighlight('你就是海海海 你就像海海海', <String>['海海海'])),
      '你就是[海海海] 你就像[海海海]',
    );
  });

  test('不区分大小写，保留原文的大小写', () {
    expect(
      flat(splitHighlight('Time Machine', <String>['time'])),
      '[Time] Machine',
    );
  });

  test('多个词：各自命中；同一处取更长的', () {
    expect(flat(splitHighlight('海海海 小雪', <String>['海', '海海海'])), '[海海海] 小雪');
    expect(
      flat(splitHighlight('小雪的海海海', <String>['小雪', '海海海'])),
      '[小雪]的[海海海]',
    );
  });

  test('没命中：整段不高亮', () {
    final List<HighlightSpan> spans = splitHighlight('山河错落', <String>['海海海']);
    expect(spans.length, 1);
    expect(spans.single.highlighted, isFalse);
  });

  test('空词、空白词被忽略；空文字返回空列表', () {
    expect(flat(splitHighlight('abc', <String>['', '  '])), 'abc');
    expect(splitHighlight('', <String>['a']), isEmpty);
    expect(flat(splitHighlight('abc', const <String>[])), 'abc');
  });

  test('词里有正则特殊字符也按字面匹配', () {
    expect(
      flat(splitHighlight('a.b(c)+d', <String>['.', '(c)+'])),
      'a[.]b[(c)+]d',
    );
  });

  test('中文标点、括号里的内容也能命中', () {
    expect(
      flat(splitHighlight('海海海 (DJ版)', <String>['海海海'])),
      '[海海海] (DJ版)',
    );
  });
}
