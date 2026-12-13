import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/playlist_detail.dart';
import '../viewmodels/song.dart';

/// 歌单详情页的数据。
///
/// 两段式加载：大歌单的 `/playlist/detail`（头部 + 最多 1000 首）本身就慢，
/// 所以同时发一页 `/playlist/track/all`（20 首）——谁先到先渲染：列表可以先铺，
/// 头部晚一点补，进页面不用等一整个大响应。
///
/// 滚动到底每 20 首补一页；「播放全部」要完整队列时用 [ensureAllSongs] 一次补齐。
class PlaylistDetailStore extends ChangeNotifier {
  PlaylistDetailStore(this._repo);

  final NcmRepository _repo;

  /// 列表每页首数
  static const int pageSize = 20;

  /// 与后端 GET 缓存（2 分钟）对齐，重复进出歌单不再重复拉大响应
  static const Duration cacheTtl = Duration(minutes: 2);

  static final Map<int, _CacheEntry> _cache = <int, _CacheEntry>{};

  int? _id;
  PlaylistDetail? _detail;
  List<Song> _songs = const <Song>[];
  int _visible = 0;
  bool _loading = false;
  bool _listLoading = false;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  String? _error;
  int _generation = 0;
  bool _disposed = false;

  PlaylistDetail? get detail => _detail;

  /// 已取到（不一定已展示）的歌曲，按歌单顺序
  List<Song> get songs => _songs;

  /// 当前列表展示到第几首
  int get visibleCount => _visible;

  bool get loading => _loading;
  bool get listLoading => _listLoading;
  bool get loadingMore => _loadingMore;

  /// 只在整页完全没有数据时才有值；头部失败但列表已有一页时不打整页错误
  String? get error => _error;

  /// 还有没有下一页：本地展示没到底，或上游还有没取的
  bool get hasMore {
    if (_reachedEnd) {
      return false;
    }
    if (_visible < _songs.length) {
      return true;
    }
    final PlaylistDetail? detail = _detail;
    return detail != null && _songs.length < detail.trackCount;
  }

  /// 第 [index] 首（越界返回 null）
  Song? songAt(int index) {
    if (index < 0 || index >= _songs.length) {
      return null;
    }
    return _songs[index];
  }

  /// 拉取歌单。已在内存里的同一歌单直接复用；[refresh] 绕过缓存（下拉刷新）。
  Future<void> load(int playlistId, {bool refresh = false}) async {
    if (!refresh &&
        _id == playlistId &&
        (_detail != null || _songs.isNotEmpty)) {
      return;
    }
    _id = playlistId;
    _error = null;
    _reachedEnd = false;
    final int generation = ++_generation;

    final _CacheEntry? cached = refresh ? null : _cache[playlistId];
    if (cached != null && !cached.isExpired) {
      _detail = cached.detail;
      _songs = cached.detail.songs;
      _visible = math.min(pageSize, _songs.length);
      _loading = false;
      _listLoading = false;
      _safeNotify();
      return;
    }

    // 下拉刷新保留旧内容：列表不闪骨架、头部胶囊也不会退化成「分享/评论/收藏」
    _loading = _detail == null;
    _listLoading = _songs.isEmpty;
    _safeNotify();

    final Future<Result<PlaylistDetail>> detailFuture = _repo.playlistDetail(
      playlistId,
      refresh: refresh,
    );
    final Future<Result<List<Song>>> pageFuture = _repo.playlistSongsPage(
      playlistId,
      offset: 0,
      limit: pageSize,
      refresh: refresh,
    );

    // 第一页先到就先铺列表：头部可以后补，列表不必等整个详情
    unawaited(
      pageFuture.then((Result<List<Song>> result) {
        if (_disposed || generation != _generation) {
          return;
        }
        if (result is Ok<List<Song>> && (refresh || _songs.isEmpty)) {
          _songs = List<Song>.unmodifiable(result.value);
          _visible = math.min(math.max(_visible, pageSize), _songs.length);
          _listLoading = false;
          _safeNotify();
        }
      }),
    );

    final Result<PlaylistDetail> detailResult = await detailFuture;
    if (_disposed || generation != _generation) {
      return;
    }
    _loading = false;
    _listLoading = false;
    if (detailResult is Err<PlaylistDetail>) {
      // 列表已经有一页时只把头部空着，不把整页打成错误页
      if (_songs.isEmpty) {
        _error = detailResult.error.message;
      }
      _safeNotify();
      return;
    }

    final PlaylistDetail detail = (detailResult as Ok<PlaylistDetail>).value;
    _detail = detail;
    // detail 自带 ≤1000 首，比一页更全，直接当数据源；展示数量不变，避免刷屏
    if (refresh || detail.songs.length >= _songs.length) {
      _songs = detail.songs;
      _visible = _visible == 0
          ? math.min(pageSize, _songs.length)
          : math.min(_visible, _songs.length);
    }
    _cache[playlistId] = _CacheEntry(detail, DateTime.now());
    _safeNotify();
  }

  /// 下拉刷新：忽略缓存重拉
  Future<void> refresh() async {
    final int? id = _id;
    if (id == null) {
      return;
    }
    await load(id, refresh: true);
  }

  /// 滚到底：本地还有就直接多展示 20 首，不够再拉一页
  Future<void> loadMore() async {
    if (_loading || _loadingMore || !hasMore) {
      return;
    }
    if (_visible < _songs.length) {
      _visible = math.min(_visible + pageSize, _songs.length);
      _safeNotify();
      return;
    }
    final int? id = _id;
    if (id == null) {
      return;
    }
    final int generation = _generation;
    _loadingMore = true;
    _safeNotify();
    final Result<List<Song>> result = await _repo.playlistSongsPage(
      id,
      offset: _songs.length,
      limit: pageSize,
    );
    if (_disposed || generation != _generation) {
      return;
    }
    _loadingMore = false;
    if (result is Ok<List<Song>>) {
      if (result.value.isEmpty) {
        _reachedEnd = true;
      } else {
        _songs = List<Song>.unmodifiable(<Song>[..._songs, ...result.value]);
        _visible = math.min(_visible + result.value.length, _songs.length);
      }
    }
    _safeNotify();
  }

  /// 「播放全部」用：本地不够就把剩余一次补齐（最多一次大请求）。
  Future<List<Song>> ensureAllSongs() async {
    final PlaylistDetail? detail = _detail;
    final int? id = _id;
    if (detail == null || id == null || _songs.length >= detail.trackCount) {
      return _songs;
    }
    final int generation = _generation;
    final Result<List<Song>> result = await _repo.playlistSongsPage(
      id,
      offset: _songs.length,
      limit: detail.trackCount - _songs.length,
    );
    if (_disposed || generation != _generation) {
      return _songs;
    }
    if (result is Ok<List<Song>> && result.value.isNotEmpty) {
      _songs = List<Song>.unmodifiable(<Song>[..._songs, ...result.value]);
      _safeNotify();
    }
    return _songs;
  }

  /// 单测之间清缓存用
  @visibleForTesting
  static void clearCache() {
    _cache.clear();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation += 1;
    super.dispose();
  }
}

class _CacheEntry {
  _CacheEntry(this.detail, this.storedAt);

  final PlaylistDetail detail;
  final DateTime storedAt;

  bool get isExpired =>
      DateTime.now().difference(storedAt) > PlaylistDetailStore.cacheTtl;
}
