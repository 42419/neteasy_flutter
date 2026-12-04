import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../stores/search_history_store.dart';
import '../../../stores/search_store.dart';
import '../../../theme/app_theme.dart';
import 'search_history_section.dart';
import 'search_rank_cards.dart';

/// 搜索首页：快捷入口 → 搜索历史 → 榜单卡。
///
/// 官方在历史和榜单之间还有一块「猜你喜欢」，没找到对应的接口，先不做。
class SearchHome extends StatelessWidget {
  const SearchHome({
    super.key,
    required this.onTapHistory,
    required this.onClearHistory,
  });

  /// 点了某个历史词：填进输入框并搜索
  final ValueChanged<String> onTapHistory;

  /// 点了历史的垃圾桶（外面负责弹确认框）
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    final SearchStore store = context.watch<SearchStore>();
    final SearchHistoryStore history = context.watch<SearchHistoryStore>();
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.only(top: 4, bottom: bottom + 90),
      children: <Widget>[
        const _Shortcuts(),
        if (!history.isEmpty) ...<Widget>[
          const SizedBox(height: 14),
          SearchHistorySection(
            items: history.items,
            onTapItem: onTapHistory,
            onClear: onClearHistory,
          ),
        ],
        if (store.ranks.isNotEmpty) ...<Widget>[
          const SizedBox(height: 22),
          SearchRankCards(ranks: store.ranks),
        ],
      ],
    );
  }
}

/// 顶部一排快捷入口：歌手 / 曲风 / 排行榜 / 识曲 / 听书。点击跳转先不做。
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  static const List<(IconData, String)> _entries = <(IconData, String)>[
    (Icons.person_rounded, '歌手'),
    (Icons.music_note_rounded, '曲风'),
    (Icons.leaderboard_rounded, '排行榜'),
    (Icons.mic_rounded, '识曲'),
    (Icons.menu_book_rounded, '听书'),
  ];

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
      child: Row(
        children: <Widget>[
          for (final (IconData icon, String label) in _entries)
            Expanded(
              child: Column(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 30,
                    color: colors.textPrimary.withValues(alpha: 0.78),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
