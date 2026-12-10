/// 一段带「是否高亮」的文字。联想词、歌名里命中的部分画成红色。
///
/// 放在 utils 而不是 viewmodel：它是搜索切词的返回值，viewmodel 反过来依赖它。
class HighlightSpan {
  const HighlightSpan(this.text, {this.highlighted = false});

  final String text;
  final bool highlighted;
}

/// 把 [text] 里出现的 [words] 切成片段，命中的标成高亮。
///
/// - 不区分大小写（搜「time」要能命中「Time」）
/// - 多个词同时命中同一处时，取更长的那个
/// - [words] 里的空串、纯空白会被忽略
/// - 没有任何命中时返回只有一段的列表，调用方不用再判空
List<HighlightSpan> splitHighlight(String text, List<String> words) {
  if (text.isEmpty) {
    return const <HighlightSpan>[];
  }
  final List<String> usable =
      words
          .map((String w) => w.trim())
          .where((String w) => w.isNotEmpty)
          .toList()
        // 长的排前面：正则的「或」按顺序试，这样「海海海」不会被「海」抢先吃掉
        ..sort((String a, String b) => b.length.compareTo(a.length));
  if (usable.isEmpty) {
    return <HighlightSpan>[HighlightSpan(text)];
  }
  final RegExp pattern = RegExp(
    usable.map(RegExp.escape).join('|'),
    caseSensitive: false,
  );

  final List<HighlightSpan> spans = <HighlightSpan>[];
  int cursor = 0;
  for (final RegExpMatch match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(HighlightSpan(text.substring(cursor, match.start)));
    }
    spans.add(
      HighlightSpan(text.substring(match.start, match.end), highlighted: true),
    );
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(HighlightSpan(text.substring(cursor)));
  }
  return spans;
}
