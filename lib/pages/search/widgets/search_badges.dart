import 'package:material_ui/material_ui.dart';

import '../../../components/tag_badges.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/search.dart';

/// 歌名下面的角标行：原唱 / VIP / 音质（超清母带、沉浸声、SQ…）。
class SongBadges extends StatelessWidget {
  const SongBadges({super.key, required this.badges});

  final List<String> badges;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty) {
      return const SizedBox.shrink();
    }

    final Color qualityTag = AppTheme.searchOf(context).qualityTag;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final String label in badges)
          Padding(
            // 两个角标之间只隔 2.4dp，这里取 3
            padding: const EdgeInsets.only(right: 3),
            child: (label == '原唱' || label == 'VIP')
                ? FilledTag(label: label, color: AppTheme.highlight)
                : OutlineTag(label: label, color: qualityTag),
          ),
      ],
    );
  }
}

/// 红底白字标签：原唱、VIP。
/// 结果行最下面的小标签：「最近听过」「万人评论>」，最多两个。
///
/// 字号只有 8sp（红字字高 7.06dp、每字 7.37dp 宽），
/// 我们原来 10.5sp 大出三成，胶囊跟着胖一圈；内边距与间距按同比例收到 3 / 4。
class SearchLabelChips extends StatelessWidget {
  const SearchLabelChips({super.key, required this.labels});

  final List<SearchLabel> labels;

  @override
  Widget build(BuildContext context) {
    final Color fill = AppTheme.searchOf(context).labelChipFill;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: <Widget>[
        for (final SearchLabel label in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label.text,
                  style: const TextStyle(
                    fontSize: 8,
                    height: 1.2,
                    color: AppTheme.highlight,
                  ),
                ),
                if (label.clickable)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 10,
                    color: AppTheme.highlight,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 歌词结果里「词」字的小方块。14dp，和歌词正文左缘隔 3dp。
class LyricMark extends StatelessWidget {
  const LyricMark({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SearchColors search = AppTheme.searchOf(context);
    return Container(
      width: 14,
      height: 14,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: search.lyricMark,
        borderRadius: BorderRadius.circular(2.5),
      ),
      child: Text(
        '词',
        style: TextStyle(fontSize: 9, height: 1, color: colors.onMedia),
      ),
    );
  }
}
