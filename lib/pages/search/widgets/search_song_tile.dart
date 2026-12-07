import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../viewmodels/search.dart';
import 'highlight_text.dart';
import 'search_badges.dart';

/// 「单曲」结果的一行：歌名（带别名）/ 角标 + 歌手 - 专辑 / 小标签，右边红心、加入、更多。
class SearchSongTile extends StatelessWidget {
  const SearchSongTile({
    super.key,
    required this.hit,
    required this.words,
    required this.onTap,
  });

  final SearchSongHit hit;

  /// 要标红的词
  final List<String> words;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String title = hit.alias.isEmpty
        ? hit.song.name
        : '${hit.song.name} (${hit.alias})';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppTheme.pagePadding, 10, 6, 10),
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
                      fontSize: 17,
                      height: 1.3,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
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
                  if (hit.labels.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 5),
                    SearchLabelChips(labels: hit.labels),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            _Trailing(hit: hit, colors: colors),
          ],
        ),
      ),
    );
  }
}

/// 右侧一排：红心（右上角挂着数量）、加入歌单、更多。目前只展示，不响应点击。
class _Trailing extends StatelessWidget {
  const _Trailing({required this.hit, required this.colors});

  final SearchSongHit hit;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: 44,
          height: 32,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Positioned(
                left: 4,
                bottom: 2,
                child: Icon(
                  hit.stared
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 24,
                  color: hit.stared ? AppTheme.brand : colors.textTertiary,
                ),
              ),
              if (hit.starCountDesc.isNotEmpty)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Text(
                    hit.starCountDesc,
                    style: TextStyle(
                      fontSize: 9,
                      height: 1,
                      color: hit.stared ? AppTheme.brand : colors.textTertiary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Icon(Icons.playlist_add_rounded, size: 26, color: colors.textTertiary),
        const SizedBox(width: 2),
        Icon(Icons.more_vert_rounded, size: 22, color: colors.textTertiary),
      ],
    );
  }
}
