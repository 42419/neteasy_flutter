import 'package:material_ui/material_ui.dart';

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
            padding: const EdgeInsets.only(right: 4),
            child: (label == '原唱' || label == 'VIP')
                ? FilledTag(label: label, color: AppTheme.brand)
                : OutlineTag(label: label, color: qualityTag),
          ),
      ],
    );
  }
}

/// 红底白字标签：原唱、VIP。
class FilledTag extends StatelessWidget {
  const FilledTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // 压在彩色实底上的前景色，深浅色都是白（不走 colorsOf 的主题切换）
    final Color onFill = AppTheme.colorsOf(context).onMedia;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, height: 1.5, color: onFill),
      ),
    );
  }
}

/// 带描边的小角标：原唱、VIP、超清母带，联想里的「听过」「热搜」也是这个样子。
class OutlineTag extends StatelessWidget {
  const OutlineTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 0.8),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, height: 1.4, color: color),
      ),
    );
  }
}

/// 结果行最下面的小标签：「最近听过」「万人评论>」，最多两个。
class SearchLabelChips extends StatelessWidget {
  const SearchLabelChips({super.key, required this.labels});

  final List<SearchLabel> labels;

  @override
  Widget build(BuildContext context) {
    final Color fill = AppTheme.searchOf(context).labelChipFill;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: <Widget>[
        for (final SearchLabel label in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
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
                    fontSize: 10.5,
                    height: 1.2,
                    color: AppTheme.brand,
                  ),
                ),
                if (label.clickable)
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 12,
                    color: AppTheme.brand,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 歌词结果里「词」字的小方块。
class LyricMark extends StatelessWidget {
  const LyricMark({super.key});

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SearchColors search = AppTheme.searchOf(context);
    return Container(
      width: 17,
      height: 17,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: search.lyricMark,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        '词',
        style: TextStyle(fontSize: 11, height: 1, color: colors.onMedia),
      ),
    );
  }
}
