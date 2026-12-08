import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../viewmodels/search.dart';
import 'highlight_text.dart';
import 'search_badges.dart';

/// 「歌词」结果的一行：歌名 / 角标 + 歌手 - 专辑，下面是命中的几行歌词，
/// 点「展开歌词」显示整首（命中的词标红），点「收起歌词」折回去。
class SearchLyricTile extends StatelessWidget {
  const SearchLyricTile({
    super.key,
    required this.hit,
    required this.words,
    required this.expanded,
    required this.onToggle,
    required this.onTap,
  });

  final SearchLyricHit hit;

  /// 歌名、歌手里要标红的词（用户搜的词）
  final List<String> words;

  final bool expanded;
  final VoidCallback onToggle;

  /// 点歌名那一块：播放这首
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String title = hit.alias.isEmpty
        ? hit.song.name
        : '${hit.song.name} (${hit.alias})';
    // 歌词里标红的是服务端算出来的命中词，没有就退回用户搜的词
    final List<String> lyricWords = hit.highlightText.isEmpty
        ? words
        : <String>[hit.highlightText, ...words];

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppTheme.pagePadding, 10, 6, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            onTap: onTap,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      HighlightText(
                        title,
                        words: words,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.3,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: <Widget>[
                          SongBadges(badges: hit.badges),
                          Expanded(
                            child: HighlightText(
                              hit.artistLine,
                              words: words,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 13,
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
                const SizedBox(width: 6),
                Icon(
                  Icons.playlist_add_rounded,
                  size: 26,
                  color: colors.textTertiary,
                ),
                const SizedBox(width: 10),
                Icon(
                  Icons.more_vert_rounded,
                  size: 22,
                  color: colors.textTertiary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: LyricMark(),
                ),
                const SizedBox(width: 10),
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
          ),
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(27, 10, 0, 2),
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
                    size: 18,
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
