import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/search.dart';
import 'highlight_text.dart';
import 'search_badges.dart';

/// 「歌词」结果的一行：歌名 / 角标 + 歌手 - 专辑，下面是命中的几行歌词，
/// 点「展开歌词」显示整首（命中的词标红），点「收起歌词」折回去。
///
/// 歌名、歌词正文、「展开歌词」共用一个左缩进（「词」方块 14 + 间距 3），
/// 行末是分享与更多，行与行之间用一条细分割线隔开。
class SearchLyricTile extends StatelessWidget {
  const SearchLyricTile({
    super.key,
    required this.hit,
    required this.words,
    required this.stared,
    required this.expanded,
    required this.onToggle,
    required this.onTap,
  });

  /// 「词」方块 14 + 与正文之间 3
  static const double _textIndent = 17;

  final SearchLyricHit hit;

  /// 歌名、歌手里要标红的词（用户搜的词）
  final List<String> words;

  /// 是否已喜欢：歌词接口不带这个字段，由 SearchStore 用单曲结果补
  final bool stared;

  final bool expanded;
  final VoidCallback onToggle;

  /// 点歌名那一块：播放这首
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final TextStyle titleStyle = TextStyle(
      fontSize: 15,
      height: 1.3,
      color: colors.textPrimary,
    );
    // 歌词里标红的是服务端算出来的命中词，没有就退回用户搜的词
    final List<String> lyricWords = hit.highlightText.isEmpty
        ? words
        : <String>[hit.highlightText, ...words];

    return Container(
      padding: const EdgeInsets.fromLTRB(AppTheme.pagePadding, 12, 16, 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider, width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.only(left: _textIndent),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        HighlightText(
                          hit.title,
                          words: words,
                          maxLines: 1,
                          style: titleStyle,
                          // 括号部分跟歌名同字号，只换成中灰
                          suffix: hit.titleSuffix.isEmpty
                              ? null
                              : hit.titleSuffix,
                          suffixStyle: titleStyle.copyWith(
                            color: colors.textAlias,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: <Widget>[
                            // 已喜欢的歌在标签行最前面挂一颗红心；这里没有数量要压，
                            // 用整颗的实心心（带缺口的那张留给单曲行）
                            if (stared) ...<Widget>[
                              SvgPicture.asset(
                                AppConstants.searchHeartFullIcon,
                                width: 9,
                                height: 8.4,
                                colorFilter: ColorFilter.mode(
                                  AppTheme.highlight,
                                  BlendMode.srcIn,
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                            SongBadges(badges: hit.badges),
                            Expanded(
                              child: HighlightText(
                                hit.artistLine,
                                words: words,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 行末两个图标都套 22dp 的框，视觉位置与点击区一致
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Center(
                      child: SvgPicture.asset(
                        AppConstants.searchAddToNextIcon,
                        width: 16,
                        height: 18,
                        colorFilter: ColorFilter.mode(
                          colors.textTertiary,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Center(
                      child: SvgPicture.asset(
                        AppConstants.moreIcon,
                        width: 4,
                        height: 15,
                        colorFilter: ColorFilter.mode(
                          colors.textSecondary,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: LyricMark(),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: HighlightText(
                  // 命中的片段在末尾可能带多余的空行，去掉再显示
                  (expanded ? hit.lyric : hit.matchedLyric).trim(),
                  words: lyricWords,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.only(left: _textIndent, top: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    expanded ? '收起歌词' : '展开歌词',
                    style: TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
