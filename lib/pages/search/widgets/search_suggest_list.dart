import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../components/tag_badges.dart';
import '../../../viewmodels/search.dart';
import 'highlight_text.dart';
import 'search_badges.dart';

/// 输入时的联想列表：行首图标（时钟 / 放大镜）、联想词（命中的前缀标红）、
/// 行尾标签（红心、「听过」「热搜」「词」）。
class SearchSuggestList extends StatelessWidget {
  const SearchSuggestList({
    super.key,
    required this.suggestions,
    required this.onTap,
  });

  final List<SearchSuggestion> suggestions;
  final ValueChanged<SearchSuggestion> onTap;

  /// 行高
  static const double rowHeight = 46;

  /// 行首图标的宽度，分隔线从图标之后开始画
  static const double _iconSize = 16;
  static const double _iconGap = 14;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return ListView.separated(
      padding: EdgeInsets.only(bottom: bottom + 80),
      itemCount: suggestions.length,
      separatorBuilder: (BuildContext context, int index) => Divider(
        height: 0.5,
        thickness: 0.5,
        indent: AppTheme.pagePadding + _iconSize + _iconGap,
        color: colors.divider,
      ),
      itemBuilder: (BuildContext context, int index) {
        final SearchSuggestion item = suggestions[index];
        return InkWell(
          onTap: () => onTap(item),
          child: SizedBox(
            height: rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.pagePadding,
              ),
              child: Row(
                children: <Widget>[
                  _LeadingIcon(url: item.iconUrl, colors: colors),
                  const SizedBox(width: _iconGap),
                  Flexible(
                    child: HighlightText.spans(
                      item.spans,
                      maxLines: 1,
                      style: TextStyle(fontSize: 16, color: colors.textPrimary),
                    ),
                  ),
                  if (item.tagUrl.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 6),
                    CachedNetworkImage(
                      imageUrl: item.tagUrl,
                      height: 16,
                      // 「词」标签是单色蒙版图（skinType=iconL3），按主题染色后
                      // 透明字镂空处透出页面底色，浅色蓝底、深色提亮；红心等
                      // 彩色图片（skinType 为空）保持原色，不能一起染。
                      color: item.skinType == 'iconL3' ? colors.linkText : null,
                      colorBlendMode: BlendMode.srcIn,
                      errorWidget: (
                        BuildContext context,
                        String url,
                        Object error,
                      ) => const SizedBox.shrink(),
                    ),
                  ],
                  if (item.tag.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 6),
                    _TextTag(text: item.tag),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 行首图标：服务端给了图片就用图片（历史记录是时钟），拿不到退回放大镜。
///
/// 服务端给的是黑色 PNG，深浅色都原样画的话深色主题下几乎看不见，
/// 所以要按当前主题染色（和正文同一档，和搜索框里的灰图标区分开）。
class _LeadingIcon extends StatelessWidget {
  const _LeadingIcon({required this.url, required this.colors});

  final String url;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final Color color = colors.textPrimary;
    final Widget fallback = Icon(
      Icons.search_rounded,
      size: SearchSuggestList._iconSize,
      color: color,
    );
    if (url.isEmpty) {
      return fallback;
    }
    return CachedNetworkImage(
      imageUrl: url,
      width: SearchSuggestList._iconSize,
      height: SearchSuggestList._iconSize,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      placeholder: (BuildContext context, String url) =>
          const SizedBox.shrink(),
      errorWidget: (BuildContext context, String url, Object error) => fallback,
    );
  }
}

/// 文字标签：「词」是蓝底白字的小方块（复用歌词区的 LyricMark），
/// 其余（听过、热搜…）是红色描边。
class _TextTag extends StatelessWidget {
  const _TextTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text == '词') {
      return const LyricMark();
    }
    return OutlineTag(label: text, color: AppTheme.brand);
  }
}
