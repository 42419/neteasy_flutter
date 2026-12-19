import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../api/ncm_repository.dart';
import '../../components/app_toast.dart';
import '../../components/cover_image.dart';
import '../../components/empty_hint.dart';
import '../../components/error_retry.dart';
import '../../components/mini_player/mini_player.dart';
import '../../components/pull_to_refresh.dart';
import '../../components/skeleton.dart';
import '../../routes/app_nav.dart';
import '../../stores/player_store.dart';
import '../../stores/playlist_detail_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/cover_palette.dart';
import '../../viewmodels/playlist.dart';
import '../../viewmodels/playlist_detail.dart';
import '../../viewmodels/song.dart';
import 'widgets/playlist_header_delegate.dart';
import 'widgets/playlist_song_row.dart';

/// 歌单详情页。
///
/// 页面级 store：滚动分页每 20 首一拉，详情（头部）与第一页并行加载，
/// 谁先到先渲染。几何与交互按 1:1 规格实现，
/// 规格见 `docs/playlist-page-spec-2026-12-13.md`。
class PlaylistDetailPage extends StatelessWidget {
  const PlaylistDetailPage({super.key, required this.playlistId, this.preview});

  final int playlistId;

  /// 从列表页带进来的歌单信息：详情还没到之前先铺头部（名称/封面/播放量）。
  /// 深链进来时可以为 null。
  final Playlist? preview;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PlaylistDetailStore>(
      create: (BuildContext context) =>
          PlaylistDetailStore(context.read<NcmRepository>()),
      child: _PlaylistDetailView(playlistId: playlistId, preview: preview),
    );
  }
}

class _PlaylistDetailView extends StatefulWidget {
  const _PlaylistDetailView({required this.playlistId, this.preview});

  final int playlistId;
  final Playlist? preview;

  @override
  State<_PlaylistDetailView> createState() => _PlaylistDetailViewState();
}

class _PlaylistDetailViewState extends State<_PlaylistDetailView> {
  final ScrollController _scroll = ScrollController();

  /// 头部背景主题色（由歌单封面算出来）
  Color? _headerColor;
  String _colorSourceUrl = '';
  int _colorAttempts = 0;

  /// 是否还在封面背景上（状态栏图标要白色）
  bool _onCover = true;

  /// 顶部下拉的额外距离（负向滚动 + 刷新指示器占位）：用来把主题色背景补满，
  /// 否则下拉时会从上面露出页面底色，像破了个洞
  final ValueNotifier<double> _overscroll = ValueNotifier<double>(0);

  /// 下拉刷新的视觉位移（留白 + 越界）：顶栏靠它反向抵消、钉在状态栏下面
  final ValueNotifier<double> _pull = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<PlaylistDetailStore>().load(widget.playlistId));
      }
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _overscroll.dispose();
    _pull.dispose();
    super.dispose();
  }

  void _onScroll() {
    final PlaylistDetailStore store = context.read<PlaylistDetailStore>();
    if (_scroll.position.extentAfter < 600) {
      unawaited(store.loadMore());
    }
    final double collapse =
        (_scroll.offset / PlaylistHeaderDelegate.collapseDistance).clamp(
          0.0,
          1.0,
        );
    final bool onCover = collapse < 0.5;
    if (onCover != _onCover) {
      setState(() => _onCover = onCover);
    }
    final double overscroll = _scroll.hasClients && _scroll.offset < 0
        ? -_scroll.offset
        : 0;
    if ((overscroll - _overscroll.value).abs() > 0.5) {
      _overscroll.value = overscroll;
    }
  }

  /// 歌单封面 → 头部主题色。同一张封面只算一次（工具内部有缓存）。
  void _maybeLoadColor(String url) {
    if (_headerColor != null || url.isEmpty || url == _colorSourceUrl) {
      return;
    }
    if (_colorAttempts >= 2) {
      return;
    }
    _colorAttempts += 1;
    _colorSourceUrl = url;
    unawaited(
      CoverPalette.themeColor(
            url,
            diskPreset: CoverImage.presets(
              PlaylistHeaderDelegate.coverPresetWidth,
            ),
          )
          .then((Color? color) {
            if (!mounted || _colorSourceUrl != url) {
              return;
            }
            if (color == null) {
              // 失败时清掉来源，允许下一张候选封面（详情封面）再试一次
              _colorSourceUrl = '';
              return;
            }
            setState(() => _headerColor = color);
          })
          .catchError((Object _) {
            if (mounted && _colorSourceUrl == url) {
              _colorSourceUrl = '';
            }
          }),
    );
  }

  Future<void> _refresh() async {
    final PlaylistDetailStore store = context.read<PlaylistDetailStore>();
    final bool ok = await store.refresh();
    if (!mounted) {
      return;
    }
    if (!ok) {
      _toast('刷新失败，请稍后重试');
    }
  }

  void _toast(String message) => showAppToast(context, message);

  Future<void> _playAll() async {
    final PlaylistDetailStore store = context.read<PlaylistDetailStore>();
    final PlayerStore player = context.read<PlayerStore>();
    final List<Song> songs = await store.ensureAllSongs();
    if (!mounted || songs.isEmpty) {
      return;
    }
    unawaited(player.playQueue(songs, sourceId: widget.playlistId));
  }

  void _playAt(int index) {
    final PlaylistDetailStore store = context.read<PlaylistDetailStore>();
    if (index < 0 || index >= store.songs.length) {
      return;
    }
    unawaited(
      context.read<PlayerStore>().playQueue(
        store.songs,
        index: index,
        sourceId: widget.playlistId,
      ),
    );
  }

  SystemUiOverlayStyle _overlayStyle() {
    final SystemUiOverlayStyle base = AppTheme.systemUiOverlayStyle(context);
    if (!_onCover) {
      return base;
    }
    return base.copyWith(
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    );
  }

  @override
  Widget build(BuildContext context) {
    final PlaylistDetailStore store = context.watch<PlaylistDetailStore>();
    final PlaylistDetail? detail = store.detail;
    final Playlist? preview = widget.preview;
    final PlaylistColors palette = AppTheme.playlistOf(context);
    final AppColors colors = AppTheme.colorsOf(context);
    final bool liked = detail?.isLikedMusic ?? preview?.isLikedMusic ?? false;
    final bool subscribed = detail?.subscribed ?? preview?.subscribed ?? false;

    // 头部封面：普通歌单用接口封面；我喜欢的音乐用第一首歌封面（再叠白心）
    final String coverUrl = liked
        ? (detail != null && detail.songs.isNotEmpty
              ? detail.songs.first.coverUrl
              : '')
        // 优先用列表页带进来的封面：同一张图首页/我的页已经加载过，
        // 档位也按列表卡算，进页面直接命中缓存不闪
        : ((preview != null && preview.coverUrl.isNotEmpty)
              ? preview.coverUrl
              : (detail?.coverUrl ?? ''));
    // 主题色按「歌单封面」算：喜欢歌单的接口封面是默认黑心图（→ 灰）
    // 列表页已经下载过这张封面了：优先拿它取色，省掉一次独立请求；
    // 深链进来没有 preview 时才用详情里的封面
    final String colorSource = (preview != null && preview.coverUrl.isNotEmpty)
        ? preview.coverUrl
        : (detail?.coverUrl ?? '');
    // 取色用和显示完全相同的 URL：同一个缓存文件，不为取色多发一次请求
    final String paletteUrl = CoverImage.displayUrl(
      colorSource,
      logicalWidth: PlaylistHeaderDelegate.coverPresetWidth,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _maybeLoadColor(paletteUrl);
      }
    });

    final String title =
        detail?.displayTitle ?? (liked ? '我喜欢的音乐' : (preview?.name ?? ''));
    final String creatorName =
        detail?.creatorName ?? preview?.creatorName ?? '';
    final String creatorAvatarUrl =
        detail?.creatorAvatarUrl ?? preview?.creatorAvatarUrl ?? '';
    final String description = detail?.description ?? '';
    final int playCount = detail?.playCount ?? preview?.playCount ?? 0;
    final String tag = detail != null && detail.tags.isNotEmpty
        ? detail.tags.first
        : '';
    final int trackCount = detail?.trackCount ?? preview?.trackCount ?? 0;
    final String subtitle =
        detail?.countLine ?? (trackCount > 0 ? '$trackCount首' : '');
    final int? playingId = context.select<PlayerStore, int?>(
      (PlayerStore player) => player.currentSongId,
    );

    final bool failed = store.error != null && store.songs.isEmpty;
    final bool showSkeleton =
        (store.listLoading || store.loading) && store.songs.isEmpty && !failed;

    final List<Widget> slivers = <Widget>[];
    slivers.add(
      SliverPersistentHeader(
        pinned: true,
        delegate: PlaylistHeaderDelegate(
          statusBarHeight: MediaQuery.paddingOf(context).top,
          brightness: Theme.of(context).brightness,
          coverUrl: coverUrl,
          likedMusic: liked,
          subscribed: subscribed,
          themeColor: _headerColor,
          title: title,
          creatorName: creatorName,
          creatorAvatarUrl: creatorAvatarUrl,
          description: description,
          playCount: playCount,
          tag: tag,
          shareCount: detail?.shareCount,
          commentCount: detail?.commentCount,
          subscribedCount: detail?.subscribedCount,
          subtitle: subtitle,
          onBack: () => Navigator.of(context).maybePop(),
          onSearch: () => _toast('歌单内搜索暂未支持'),
          onMore: () => _toast('更多操作暂未支持'),
          onShare: () => _toast('分享暂未支持'),
          onComment: () => _toast('评论暂未支持'),
          onCollect: () => _toast('收藏暂未支持'),
          onDescription: () {
            final PlaylistDetail? current = detail;
            if (current == null) {
              return;
            }
            AppNav.openPlaylistIntro(
              context,
              detail: current,
              themeColor: _headerColor,
              // 列表页已经在显示的那张封面：进介绍页直接复用，不再请求
              coverUrl: coverUrl,
            );
          },
          onPlayAll: store.songs.isEmpty ? null : () => unawaited(_playAll()),
          onFilter: () => _toast('筛选暂未支持'),
          onDownload: () => _toast('下载暂未支持'),
          onMultiSelect: () => _toast('多选暂未支持'),
          pullDown: _pull,
        ),
      ),
    );

    if (failed) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorRetry(message: store.error!, onRetry: store.refresh),
        ),
      );
    } else if (showSkeleton) {
      slivers.add(const SliverToBoxAdapter(child: _ListSkeleton()));
    } else if (detail != null && detail.trackCount == 0) {
      slivers.add(
        const SliverToBoxAdapter(
          child: EmptyHint(
            text: '歌单暂无歌曲',
            padding: EdgeInsets.symmetric(vertical: 80),
          ),
        ),
      );
    } else {
      slivers.add(
        SliverList.builder(
          itemCount: store.visibleCount,
          itemBuilder: (BuildContext context, int index) {
            final Song? song = store.songAt(index);
            if (song == null) {
              return const SizedBox.shrink();
            }
            if (index == store.visibleCount - 1) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  unawaited(store.loadMore());
                }
              });
            }
            return PlaylistSongRow(
              song: song,
              playing: song.id == playingId,
              onTap: () => _playAt(index),
              onMore: () => _toast('更多操作暂未支持'),
            );
          },
        ),
      );
      if (store.loadingMore) {
        slivers.add(
          const SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          ),
        );
      }
    }
    slivers.add(
      SliverToBoxAdapter(
        child: Builder(
          builder: (BuildContext context) =>
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 16),
        ),
      ),
    );

    final Widget body = PullToRefresh(
      onRefresh: _refresh,
      // 指示器放到顶栏下面、封面标题上面；顶栏下拉时钉住不动
      indicatorTop:
          MediaQuery.paddingOf(context).top +
          PlaylistHeaderDelegate.topBarHeight,
      indicatorColor: colors.onMedia,
      pullValue: _pull,
      builder: (BuildContext context, double extraTop) => Stack(
        children: <Widget>[
          // 下拉/刷新时把顶部露出的区域填成头部主题色，视觉上像头部被拉长
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ValueListenableBuilder<double>(
              valueListenable: _overscroll,
              builder: (BuildContext context, double overscroll, Widget? _) {
                final double fill = extraTop + overscroll;
                if (fill <= 0) {
                  return const SizedBox.shrink();
                }
                return SizedBox(
                  // 多铺 2dp 盖住和头部之间的 1px 接缝（否则下拉时会出现一条白线）
                  height: fill + 2,
                  child: ColoredBox(
                    color: palette.headerTopOf(
                      _headerColor ?? palette.headerFallback,
                    ),
                  ),
                );
              },
            ),
          ),
          CustomScrollView(
            controller: _scroll,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: <Widget>[
              SliverToBoxAdapter(child: SizedBox(height: extraTop)),
              ...slivers,
            ],
          ),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _overlayStyle(),
      child: Scaffold(
        backgroundColor: palette.pageBackground,
        extendBody: true,
        bottomNavigationBar: MiniPlayerBar(
          safeBottom: true,
          scrimColor: palette.pageBackground,
        ),
        body: MiniPlayerBodyInset(child: body),
      ),
    );
  }
}

/// 首次进入时的骨架：行高/封面尺寸与真实行一致，数据到了不跳
class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < 8; i += 1)
          SizedBox(
            height: PlaylistSongRow.rowHeight,
            child: Padding(
              padding: const EdgeInsets.only(left: 16, right: 16),
              child: Row(
                children: <Widget>[
                  SkeletonBone(
                    width: PlaylistSongRow.coverSize,
                    height: PlaylistSongRow.coverSize,
                    radius: 4,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SkeletonBone(width: 150 + (i % 3) * 20, height: 14),
                        const SizedBox(height: 8),
                        SkeletonBone(width: 210, height: 11),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
