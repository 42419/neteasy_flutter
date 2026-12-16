import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../components/error_retry.dart';
import '../../../constants/app_constants.dart';
import '../../../stores/search_history_store.dart';
import '../../../stores/search_store.dart';
import '../../../theme/app_theme.dart';
import 'search_history_section.dart';
import 'search_rank_cards.dart';

/// 搜索首页：快捷入口 → 搜索历史 → 榜单卡。
///
/// 在历史和榜单之间还有一块「猜你喜欢」，没找到对应的接口，先不做。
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
      padding: EdgeInsets.only(top: 20, bottom: bottom + 90),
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
          // 默认词与榜单分开请求：榜单成功时也要把默认词的失败和重试露出来
          if (store.homeError != null)
            ErrorRetry(
              message: '部分内容加载失败：${store.homeError}',
              onRetry: store.loadHome,
              spacing: 8,
            ),
        ] else if (store.homeError != null) ...<Widget>[
          const SizedBox(height: 22),
          ErrorRetry(message: store.homeError!, onRetry: store.loadHome),
        ],
      ],
    );
  }
}

/// 顶部一排快捷入口：歌手 / 曲风 / 排行榜 / 识曲 / 听书。点击跳转先不做。
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  static const List<(String, String)> _entries = <(String, String)>[
    (AppConstants.searchSingerIcon, '歌手'),
    (AppConstants.searchStyleIcon, '曲风'),
    (AppConstants.searchRankingIcon, '排行榜'),
    (AppConstants.searchIdentifyIcon, '识曲'),
    (AppConstants.searchAudiobookIcon, '听书'),
  ];

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SearchColors search = AppTheme.searchOf(context);
    final Color iconColor = search.shortcutIcon;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
      child: Row(
        children: <Widget>[
          for (final (String asset, String label) in _entries)
            Expanded(
              child: Column(
                children: <Widget>[
                  SvgPicture.asset(
                    asset,
                    width: 25,
                    height: 25,
                    colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                  ),
                  const SizedBox(height: 4),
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
