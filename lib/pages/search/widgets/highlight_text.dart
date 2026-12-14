import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../utils/highlight.dart';

/// 带关键词高亮的一行（或几行）文字：命中的部分画成品牌红，其余按 [style]。
class HighlightText extends StatelessWidget {
  /// 直接用切好的片段（联想接口自带高亮信息）
  const HighlightText.spans(
    this.spans, {
    super.key,
    required this.style,
    this.maxLines,
    this.suffix,
    this.suffixStyle,
  });

  /// 自己按关键词去切
  HighlightText(
    String text, {
    super.key,
    required List<String> words,
    required this.style,
    this.maxLines,
    this.suffix,
    this.suffixStyle,
  }) : spans = splitHighlight(text, words);

  final List<HighlightSpan> spans;
  final TextStyle style;
  final int? maxLines;

  /// 接在正文后面的一段（歌名括号里的别名）。字号跟 [style] 一样，
  /// 只换颜色：拼进同一个字符串就没办法单独上色了。
  final String? suffix;
  final TextStyle? suffixStyle;

  @override
  Widget build(BuildContext context) {
    final TextStyle highlighted = style.copyWith(color: AppTheme.highlight);
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          for (final HighlightSpan span in spans)
            TextSpan(
              text: span.text,
              style: span.highlighted ? highlighted : style,
            ),
          if (suffix != null && suffix!.isNotEmpty)
            TextSpan(text: suffix, style: suffixStyle ?? style),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
