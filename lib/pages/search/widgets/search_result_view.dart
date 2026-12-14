import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../components/empty_hint.dart';
import '../../../components/brand_play_button.dart';
import '../../../components/error_retry.dart';
import '../../../constants/app_constants.dart';
import '../../../stores/search_store.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/search.dart';
import '../../../viewmodels/song.dart';
import 'search_lyric_tile.dart';
import 'search_song_tile.dart';

/// 搜索结果：上面「单曲 / 歌词」两个标签，下面是各自的列表（滑到底自动翻页）。
///
/// 另外还有歌单、播客、专辑等十几个标签，这里只做这两个。
class SearchResultView extends StatelessWidget {
  const SearchResultView({
    super.key,
    required this.onPlaySong,
    required this.onPlayAll,
  });

  /// 点了结果里的一首。目前只播这一首；以后要加「播放全部搜索结果」的开关，
  /// 改的是外面传进来的这个回调，这里不用动。
  final ValueChanged<Song> onPlaySong;

  /// 点了「播放全部」：以当前所有单曲结果为队列
  final ValueChanged<List<Song>> onPlayAll;

  @override
  Widget build(BuildContext context) {
    final SearchTab tab = context.select<SearchStore, SearchTab>(
      (SearchStore store) => store.tab,
    );
    return Column(
      children: <Widget>[
        const _TabRow(),
        Expanded(
          // 两个列表都留着：切标签不丢滚动位置，也不重新请求
          child: IndexedStack(
            index: tab.index,
            children: <Widget>[
              _SongsTab(onPlaySong: onPlaySong, onPlayAll: onPlayAll),
              _LyricsTab(onPlaySong: onPlaySong),
            ],
          ),
        ),
      ],
    );
  }
}

class _TabRow extends StatelessWidget {
  const _TabRow();

  @override
  Widget build(BuildContext context) {
    final SearchTab tab = context.select<SearchStore, SearchTab>(
      (SearchStore store) => store.tab,
    );
    final SearchStore store = context.read<SearchStore>();
    return Row(
      children: <Widget>[
        const SizedBox(width: 4),
        _TabItem(
          label: '单曲',
          selected: tab == SearchTab.songs,
          onTap: () => store.selectTab(SearchTab.songs),
        ),
        _TabItem(
          label: '歌词',
          selected: tab == SearchTab.lyrics,
          onTap: () => store.selectTab(SearchTab.lyrics),
        ),
      ],
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
        child: Column(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? colors.textPrimary : colors.textSecondary,
              ),
            ),
            const SizedBox(height: 5),
            // 选中的标签下面一小截红线；没选中的留同样高度，免得切换时文字跳动
            Container(
              width: 16,
              height: 3,
              decoration: BoxDecoration(
                color: selected ? AppTheme.brand : AppTheme.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SongsTab extends StatelessWidget {
  const _SongsTab({required this.onPlaySong, required this.onPlayAll});

  final ValueChanged<Song> onPlaySong;
  final ValueChanged<List<Song>> onPlayAll;

  @override
  Widget build(BuildContext context) {
    final SearchStore store = context.watch<SearchStore>();
    final SearchResultState<SearchSongHit> state = store.songs;
    if (!state.started || (state.loading && state.items.isEmpty)) {
      return const _Loading();
    }
    if (state.items.isEmpty) {
      final String? error = state.error;
      return error != null
          ? ErrorRetry(message: error, onRetry: store.retry)
          : const EmptyHint(text: '没有找到相关歌曲');
    }
    final List<String> words = store.highlightWords;
    return _PagedList(
      // 第一行是「播放全部」，后面才是结果
      itemCount: state.items.length + 1,
      loading: state.loading,
      error: state.error,
      hasMore: state.hasMore,
      onLoadMore: store.loadMore,
      onRetry: store.retry,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return _PlayAllRow(
            onTap: () => onPlayAll(
              state.items.map((SearchSongHit hit) => hit.song).toList(),
            ),
          );
        }
        final SearchSongHit hit = state.items[index - 1];
        return SearchSongTile(
          hit: hit,
          words: words,
          onTap: () => onPlaySong(hit.song),
        );
      },
    );
  }
}

class _LyricsTab extends StatelessWidget {
  const _LyricsTab({required this.onPlaySong});

  final ValueChanged<Song> onPlaySong;

  @override
  Widget build(BuildContext context) {
    final SearchStore store = context.watch<SearchStore>();
    final SearchResultState<SearchLyricHit> state = store.lyrics;
    if (!state.started || (state.loading && state.items.isEmpty)) {
      return const _Loading();
    }
    if (state.items.isEmpty) {
      final String? error = state.error;
      return error != null
          ? ErrorRetry(message: error, onRetry: store.retry)
          : const EmptyHint(text: '没有找到相关歌词');
    }
    final String? keyword = store.keyword;
    final List<String> words = keyword == null
        ? const <String>[]
        : <String>[keyword];
    return _PagedList(
      itemCount: state.items.length,
      loading: state.loading,
      error: state.error,
      hasMore: state.hasMore,
      onLoadMore: store.loadMore,
      onRetry: store.retry,
      itemBuilder: (BuildContext context, int index) {
        final SearchLyricHit hit = state.items[index];
        return SearchLyricTile(
          hit: hit,
          words: words,
          stared: store.isStared(hit.song.id),
          expanded: store.isLyricExpanded(hit.song.id),
          onToggle: () => store.toggleLyric(hit.song.id),
          onTap: () => onPlaySong(hit.song),
        );
      },
    );
  }
}

/// 滑到快见底时自动翻页的列表，末尾是加载中 / 失败重试的小尾巴。
class _PagedList extends StatelessWidget {
  const _PagedList({
    required this.itemCount,
    required this.itemBuilder,
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.onLoadMore,
    required this.onRetry,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final bool loading;
  final String? error;
  final bool hasMore;
  final VoidCallback onLoadMore;
  final VoidCallback onRetry;

  /// 离底部还剩多少就开始取下一页
  static const double _preloadExtent = 600;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        // 出错时不自动重试，免得网络断了每滑一下就发一次请求；让用户点尾巴上的重试
        if (error == null &&
            hasMore &&
            !loading &&
            notification.metrics.extentAfter < _preloadExtent) {
          onLoadMore();
        }
        return false;
      },
      child: ListView.builder(
        padding: EdgeInsets.only(bottom: bottom + 90),
        itemCount: itemCount + 1,
        itemBuilder: (BuildContext context, int index) {
          if (index < itemCount) {
            return itemBuilder(context, index);
          }
          if (loading) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          if (error != null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: TextButton(
                  onPressed: onRetry,
                  child: Text(
                    '加载失败，点击重试',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                ),
              ),
            );
          }
          return const SizedBox(height: 24);
        },
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

/// 「播放全部」那一行：红色圆形播放键 + 文字，右端是多选（批量操作）入口。
///
/// 右端图标 16×15dp、右边缘距屏幕 18.8dp，颜色跟正文一致；
/// 之前这一行只有左边一半。
class _PlayAllRow extends StatelessWidget {
  const _PlayAllRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppTheme.pagePadding, 12, 19, 8),
        child: Row(
          children: <Widget>[
            const BrandPlayButton(size: 23),
            const SizedBox(width: 10),
            Text(
              '播放全部',
              style: TextStyle(fontSize: 16, color: colors.textPrimary),
            ),
            const Spacer(),
            SvgPicture.asset(
              AppConstants.multiselectIcon,
              width: 16,
              height: 15,
              colorFilter: ColorFilter.mode(
                colors.textPrimary,
                BlendMode.srcIn,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
