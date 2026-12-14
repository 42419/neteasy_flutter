import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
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
    final TextStyle titleStyle = TextStyle(
      fontSize: 16,
      height: 1.3,
      color: colors.textPrimary,
    );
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
                    hit.title,
                    words: words,
                    maxLines: 1,
                    style: titleStyle,
                    // 括号部分跟歌名同字号，只换成中灰
                    suffix: hit.titleSuffix.isEmpty ? null : hit.titleSuffix,
                    suffixStyle: titleStyle.copyWith(color: colors.textAlias),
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
                            // 字高 11.3dp，12sp 正好；13sp 会顶出一截
                            fontSize: 12,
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

/// 右侧一排：红心（右上角挂着数量）、下一首播放、更多。目前只展示，不响应点击。
///
/// 尺寸与位置（406dp 宽）：心形 18.8dp、数量 7sp、
/// 「下一首播放」16×18dp、更多 22dp，三者中心线等高（都在行内垂直居中）。
/// 数量用 7sp 而不是 7.2sp：系统字体里的数字比设计稿的字形宽，
/// 沿用原字号会把「999w+」顶到下一列图标上。
class _Trailing extends StatelessWidget {
  const _Trailing({required this.hit, required this.colors});

  final SearchSongHit hit;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final Color likeColor = hit.stared
        ? AppTheme.highlight
        : colors.textTertiary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // 数量压在心形右上的缺口上：数字左端落在心宽 77% 处，
        // 顶部与心形上沿齐平——挂到心形正上方会显得整块偏高
        SizedBox(
          width: 36,
          height: 19,
          child: Stack(
            // 数字比心形宽，允许画到框外
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                left: 0,
                bottom: 0,
                child: SvgPicture.asset(
                  hit.stared
                      ? AppConstants.searchLikedIcon
                      : AppConstants.searchLikeIcon,
                  width: 19,
                  height: 19,
                  colorFilter: ColorFilter.mode(likeColor, BlendMode.srcIn),
                ),
              ),
              if (hit.starCountDesc.isNotEmpty)
                Positioned(
                  left: 14.5,
                  // 数字行高里还有一层 leading，上移 1dp 才让字形贴着心形上沿
                  top: -1,
                  child: Text(
                    hit.starCountDesc,
                    style: TextStyle(
                      fontSize: 7,
                      height: 1.3,
                      color: likeColor,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 18),
        SvgPicture.asset(
          AppConstants.searchAddToNextIcon,
          width: 16,
          height: 18,
          // 这张是空心的「加入队列 + 加号」，与心形同为次要灰
          colorFilter: ColorFilter.mode(colors.textTertiary, BlendMode.srcIn),
        ),
        const SizedBox(width: 16),
        // 「更多」是三个竖点（14×50 的原图），这里高 15dp、点宽约 3.3dp；
        // 外面套 22dp 的框，与其它行尾图标的点击区和视觉位置保持一致
        SizedBox(
          width: 22,
          height: 22,
          child: Center(
            child: SvgPicture.asset(
              AppConstants.moreIcon,
              width: 4,
              height: 15,
              colorFilter: ColorFilter.mode(
                colors.textTertiary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
