import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../components/page_snap_physics.dart';
import '../../../stores/player_store.dart';
import '../../../stores/search_store.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/rank.dart';
import '../../../viewmodels/song.dart';

/// 搜索首页底部横滑的榜单卡：每张是一个榜的前 20 首，整张整张地翻。
///
/// 几何：卡宽约为屏宽的 61%，卡与卡之间隔 11dp；停住时这张卡贴在
/// 左边 16dp 处，上一张的右缘还露出 5dp。最后一张也能吸附到左边（右侧补了空白）。
class SearchRankCards extends StatefulWidget {
  const SearchRankCards({super.key, required this.ranks});

  final List<Rank> ranks;

  @override
  State<SearchRankCards> createState() => _SearchRankCardsState();
}

class _SearchRankCardsState extends State<SearchRankCards> {
  static const double _widthFraction = 0.61;
  static const double _gap = 11;

  /// 一页的宽度（卡宽 + 间隔）。物理效果在滚动位置建好时就定了，
  /// 之后宽度变化它自己看不到，让它每次吸附时回来读这里。
  double _pageExtent = 0;

  late final PageSnapPhysics _physics = PageSnapPhysics(
    pageExtent: () => _pageExtent,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double cardWidth = width * _widthFraction;
        final double page = cardWidth + _gap;
        _pageExtent = page;
        return SizedBox(
          height: _RankCard.height,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: _physics,
            itemExtent: page,
            // 左边留 16；右边补到「最后一张也能贴到左边 16」
            padding: EdgeInsets.fromLTRB(
              AppTheme.pagePadding,
              0,
              math.max(0, width - page - AppTheme.pagePadding),
              0,
            ),
            itemCount: widget.ranks.length,
            itemBuilder: (BuildContext context, int index) => Padding(
              padding: const EdgeInsets.only(right: _gap),
              child: _RankCard(rank: widget.ranks[index]),
            ),
          ),
        );
      },
    );
  }
}

class _RankCard extends StatefulWidget {
  const _RankCard({required this.rank});

  final Rank rank;

  /// 卡片总高：标题栏 56 + 分隔线 1 + 上空 6 + 20 行 × 36 + 下空 12
  static const double headerHeight = 56;
  static const double rowHeight = 36;
  static const double height =
      headerHeight + 1 + 6 + rowHeight * SearchStore.rankSongLimit + 12;

  @override
  State<_RankCard> createState() => _RankCardState();
}

class _RankCardState extends State<_RankCard> {
  @override
  void initState() {
    super.initState();
    // 卡片出现在屏幕上时才取它的歌；ensureRankSongs 在第一次 await 之前不会通知，
    // 所以放在 initState 里是安全的
    unawaited(context.read<SearchStore>().ensureRankSongs(widget.rank.id));
  }

  void _play(List<Song> songs, int index) {
    unawaited(
      context.read<PlayerStore>().playQueue(
        songs,
        index: index,
        sourceId: widget.rank.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SearchColors search = AppTheme.searchOf(context);
    final List<Song>? songs = context.select<SearchStore, List<Song>?>(
      (SearchStore store) => store.rankSongs(widget.rank.id),
    );
    final String? error = context.select<SearchStore, String?>(
      (SearchStore store) => store.rankError(widget.rank.id),
    );
    return Container(
      height: _RankCard.height,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: _RankCard.headerHeight,
            child: Row(
              children: <Widget>[
                Flexible(
                  child: Text(
                    widget.rank.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (songs != null && songs.isNotEmpty)
                  _PlayPill(colors: colors, onTap: () => _play(songs, 0)),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: search.rankDivider),
          const SizedBox(height: 6),
          if (songs == null && error != null)
            Expanded(
              child: _RankLoadError(
                message: error,
                colors: colors,
                onRetry: () => context.read<SearchStore>().ensureRankSongs(
                  widget.rank.id,
                  force: true,
                ),
              ),
            )
          else if (songs == null)
            for (int i = 0; i < 8; i++) _SkeletonRow(colors: colors)
          else
            for (int i = 0; i < songs.length; i++)
              _RankRow(
                index: i,
                title: songs[i].name,
                colors: colors,
                onTap: () => _play(songs, i),
              ),
        ],
      ),
    );
  }
}

/// 榜单歌曲请求失败时占满列表区，避免把失败误画成永远在加载的骨架。
class _RankLoadError extends StatelessWidget {
  const _RankLoadError({
    required this.message,
    required this.colors,
    required this.onRetry,
  });

  final String message;
  final AppColors colors;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.textSecondary),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _PlayPill extends StatelessWidget {
  const _PlayPill({required this.colors, required this.onTap});

  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.play_arrow_rounded, size: 16, color: colors.textPrimary),
            Text(
              '播放',
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w500,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一行：序号（前三名红色加粗）+ 歌名。序号是纯数字，可以用数字字体。
class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.index,
    required this.title,
    required this.colors,
    required this.onTap,
  });

  final int index;
  final String title;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool top = index < 3;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: _RankCard.rowHeight,
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 28,
              child: Text(
                '${index + 1}',
                style: AppTheme.numeric(
                  TextStyle(
                    fontSize: 16,
                    fontWeight: top ? FontWeight.w700 : FontWeight.w400,
                    color: top ? AppTheme.brand : colors.textSecondary,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: top ? FontWeight.w500 : FontWeight.w400,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _RankCard.rowHeight,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 140,
          height: 14,
          decoration: BoxDecoration(
            color: colors.placeholder,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}
