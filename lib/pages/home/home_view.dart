import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'dart:async';

import '../../components/app_toast.dart';
import '../../components/cover_image.dart';
import '../../components/error_retry.dart';
import '../../components/pull_to_refresh.dart';
import '../../routes/app_nav.dart';
import '../../stores/home_store.dart';
import '../../viewmodels/home_block.dart';
import '../../viewmodels/playlist.dart';
import '../../utils/cover_palette.dart';
import 'widgets/entry_cards.dart';
import 'widgets/home_skeleton.dart';
import 'widgets/home_top_bar.dart';
import 'widgets/playlist_block.dart';
import 'widgets/rank_block.dart';
import 'widgets/section_parts.dart';
import 'widgets/song_block.dart';
import 'widgets/voice_block.dart';

/// 首页（发现音乐）。
///
/// 只做编排：顶部栏 + 入口卡 + 按 `blockCode` 分发的区块。
/// 具体卡片与行的实现都在 `widgets/` 下，这里不写样式细节。
///
/// 主体由 `/homepage/block/page` 的 `blocks` 驱动，不认识的、没内容的区块直接不画；
/// 排行榜和「我的歌单」走独立接口，按位置插进区块之间。
class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final HomeStore store = context.watch<HomeStore>();
    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const HomeTopBar(),
          Expanded(child: _buildBody(context, store)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, HomeStore store) {
    // 只有首次加载（还没有快照可铺）才会走到这里：铺骨架而不是转圈。
    // 下拉刷新时保留旧内容，由 RefreshIndicator 自己转。
    if (store.loading) {
      return HomeSkeleton(onRefresh: () => _refresh(context));
    }
    final String? error = store.error;
    if (error != null) {
      return ErrorRetry(message: error, onRetry: store.load);
    }

    final List<Widget> sections = _buildSections(context, store);
    return PullToRefresh(
      onRefresh: () => _refresh(context),
      builder: (BuildContext context, double extraTop) => CustomScrollView(
        // 允许越界：下拉时内容才会真的跟着手指走，
        // 也才量得到负偏移喂给指示器
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: <Widget>[
          // 刷新悬停时撑住位置，平时为 0
          SliverToBoxAdapter(child: SizedBox(height: extraTop)),
          SliverToBoxAdapter(
            child: EntryCards(
              entries: store.entries,
              leadImageUrl: store.dailyCover,
              onTap: (int index) => _openEntry(context, index),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 15)),
          for (final Widget section in sections)
            // 按 key 对号入座：区块增减、换位置时，各自的翻页位置不会串到别的区块上
            SliverToBoxAdapter(key: section.key, child: section),
          // extendBody 下 Scaffold 把底栏总高写进 MediaQuery 的 padding，
          // 用它留白，最后一行才不会被迷你播放器压住
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context) async {
    final HomeStore store = context.read<HomeStore>();
    await store.load();
    if (!context.mounted) {
      return;
    }
    final String? error = store.refreshError;
    if (error != null) {
      showAppToast(context, '刷新失败：$error');
    }
  }

  /// 把服务端区块、排行榜、我的歌单排成这个顺序：
  /// 推荐歌单 → 曲风歌曲 → 排行榜 → 我的歌单 → 雷达歌单 → 其余区块。
  /// 排行榜和我的歌单找不到锚点时落在末尾。
  List<Widget> _buildSections(BuildContext context, HomeStore store) {
    final List<Widget> sections = <Widget>[];
    bool ranksAdded = false;
    bool mineAdded = false;

    void addRanks() {
      if (ranksAdded || store.ranks.isEmpty) {
        return;
      }
      ranksAdded = true;
      sections.add(
        RankSection(key: const ValueKey<String>('rank'), ranks: store.ranks),
      );
    }

    void addMine() {
      if (mineAdded || store.myPlaylists.isEmpty) {
        return;
      }
      mineAdded = true;
      sections.add(_buildMyPlaylistSection(store));
    }

    // 同一个 blockCode 万一出现两次，key 也不能重复，否则整页会抛异常
    final Map<String, int> seen = <String, int>{};
    for (final HomeBlock block in store.blocks) {
      if (block.blockCode == HomeBlock.mgcPlaylist) {
        addRanks();
        addMine();
      }
      final int occurrence = seen.update(
        block.blockCode,
        (int count) => count + 1,
        ifAbsent: () => 0,
      );
      final Widget? section = _buildBlock(context, block, occurrence);
      if (section != null) {
        sections.add(section);
      }
      if (block.blockCode == HomeBlock.styleRcmd) {
        addRanks();
      }
    }
    addRanks();
    addMine();
    return sections;
  }

  /// 区块的渲染方式表。
  ///
  /// 加一种区块只在这里加一行，不用动 [_buildBlock] 的分发流程；
  /// 表里没有的 blockCode 一律不画（接口加了新板块、前端还没适配时就是这种情况）。
  static final Map<String, Widget Function(BuildContext, HomeBlock)>
  _blockBuilders = <String, Widget Function(BuildContext, HomeBlock)>{
    // 推荐歌单卡不带播放量，只有播放键
    HomeBlock.playlistRcmd: (BuildContext context, HomeBlock block) =>
        PlaylistRow(
          block: block,
          showCount: false,
          onTap: (HomeCreative creative) =>
              _openPlaylistCreative(context, creative),
        ),
    HomeBlock.mgcPlaylist: (BuildContext context, HomeBlock block) =>
        PlaylistRow(
          block: block,
          onTap: (HomeCreative creative) =>
              _openPlaylistCreative(context, creative),
        ),
    HomeBlock.officialPlaylist: (BuildContext context, HomeBlock block) =>
        PlaylistRow(
          block: block,
          onTap: (HomeCreative creative) =>
              _openPlaylistCreative(context, creative),
        ),
    // 视频合辑进的是另一个页面，本轮不接
    HomeBlock.videoPlaylist: (BuildContext context, HomeBlock block) =>
        PlaylistRow(block: block),
    // 热门播客：卡片只有封面和名字，没有播放量与播放键
    HomeBlock.voicelistRcmd: (BuildContext context, HomeBlock block) =>
        PlaylistRow(block: block, showCount: false, showPlay: false),
    HomeBlock.styleRcmd: (BuildContext context, HomeBlock block) =>
        SongBlock(block: block),
    HomeBlock.newAlbumNewSong: (BuildContext context, HomeBlock block) =>
        SongBlock(block: block),
    HomeBlock.musicPodcastRcmd: (BuildContext context, HomeBlock block) =>
        VoiceBlock(block: block),
    HomeBlock.voicebookRcmd: (BuildContext context, HomeBlock block) =>
        BookBlock(block: block),
  };

  /// 按 blockCode 选渲染方式；不认识或没内容返回 null（整块不画）。
  Widget? _buildBlock(BuildContext context, HomeBlock block, int occurrence) {
    if (block.isEmpty) {
      return null;
    }
    final Widget Function(BuildContext, HomeBlock)? build =
        _blockBuilders[block.blockCode];
    if (build == null) {
      return null;
    }
    final Widget body = build(context, block);
    return Column(
      key: ValueKey<String>('${block.blockCode}#$occurrence'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (block.hasHeader)
          SectionHeader(title: block.displayTitle, showMore: block.hasMore),
        body,
      ],
    );
  }

  /// 入口卡目前只有第一张「每日推荐」有目标页，其余先不响应
  ///
  /// DailyStore 挂在全局：首页加载时已经把同一份 `/recommend/songs` 灌进去了，
  /// 这里直接 push，进页面不用再等一次请求。
  void _openEntry(BuildContext context, int index) {
    // 只有第一张「每日推荐」有目标页；其余入口卡的 action 后端已下发但前端还没适配
    if (index != 0) {
      return;
    }
    AppNav.openDaily(context);
  }

  /// 首页歌单卡 → 歌单详情。只有 `resourceType == 'list'` 的卡能进，
  /// id 来自 `resourceId`（排行榜卡、歌曲卡、视频合辑都不走这里）。
  static void _openPlaylistCreative(
    BuildContext context,
    HomeCreative creative,
  ) {
    final HomeResource? resource = creative.primary;
    if (resource == null || resource.resourceType != 'list') {
      return;
    }
    final int id = int.tryParse(resource.resourceId) ?? 0;
    if (id <= 0) {
      return;
    }
    AppNav.openPlaylist(
      context,
      id: id,
      preview: Playlist(
        id: id,
        name: resource.displayName,
        coverUrl: resource.imageUrl.isNotEmpty
            ? resource.imageUrl
            : creative.imageUrl,
        playCount: resource.playCount,
      ),
    );
  }

  Widget _buildMyPlaylistSection(HomeStore store) {
    final String title = store.nickname.isEmpty
        ? '我的歌单'
        : '${store.nickname}的歌单';
    return Column(
      key: const ValueKey<String>('mine'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionHeader(title: title),
        HorizontalList(
          height: 200,
          itemCount: store.myPlaylists.length,
          itemBuilder: (BuildContext context, int index) {
            final Playlist playlist = store.myPlaylists[index];
            // 卡片图加载时就顺手算主题色，点进详情页直接有颜色
            if (playlist.coverUrl.isNotEmpty) {
              unawaited(
                CoverPalette.themeColor(
                  CoverImage.displayUrl(playlist.coverUrl, logicalWidth: 150),
                  diskPreset: CoverImage.presets(150),
                ),
              );
            }
            return CoverCard(
              image: playlist.coverUrl,
              // 把「我喜欢的音乐」歌单统一显示成这个名字
              name: playlist.isLikedMusic ? '我喜欢的音乐' : playlist.name,
              showPlay: false,
              onTap: () => AppNav.openPlaylist(
                context,
                id: playlist.id,
                preview: playlist,
              ),
            );
          },
        ),
      ],
    );
  }
}
