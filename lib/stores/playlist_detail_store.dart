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

  /// 每个详情可能带 1000 首歌，缓存不能只靠 TTL：过期项要清掉，
  /// 总条数也要有上限，否则连续逛大歌单会把旧详情一直留在内存里。
  static const int maxCacheEntries = 4;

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

  /// 正在进行的首次/刷新加载：补全歌曲前必须等它拿到 detail.trackCount
  Future<bool>? _loadFuture;

  /// 正在进行的翻页/补全请求：分页与播放全部共用，避免同一 offset 重复追加
  Future<bool>? _moreFuture;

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
    if (_visible < _songs.length) {
      return true;
    }
    if (_reachedEnd) {
      return false;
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
    if (!refresh && _id == playlistId) {
      final Future<bool>? inFlight = _loadFuture;
      if (inFlight != null) {
        await inFlight;
        return;
      }
      if (_detail != null || _songs.isNotEmpty) {
        return;
      }
    }
    await _runLoad(playlistId, refresh: refresh);
  }

  Future<bool> _runLoad(int playlistId, {required bool refresh}) async {
    final Future<bool> future = _load(playlistId, refresh: refresh);
    _loadFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_loadFuture, future)) {
        _loadFuture = null;
      }
    }
  }

  Future<bool> _load(int playlistId, {required bool refresh}) async {
    _id = playlistId;
    _error = null;
    _reachedEnd = false;
    // 新一代加载开始后，上一轮还在途的翻页请求不能再代表当前状态
    _loadingMore = false;
    _moreFuture = null;
    final int generation = ++_generation;

    final _CacheEntry? cached = refresh ? null : _takeCacheHit(playlistId);
    if (cached != null) {
      _detail = cached.detail;
      _songs = cached.detail.songs;
      _visible = math.min(pageSize, _songs.length);
      _loading = false;
      _listLoading = false;
      _safeNotify();
      return true;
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

    // 只有首次加载且还没有任何歌曲时才用第一页先铺列表；
    // 刷新时详情还没回来，第一页只有 20 首，绝不能覆盖已经展示的 40/60 首。
    unawaited(
      pageFuture.then((Result<List<Song>> result) {
        if (_disposed || generation != _generation) {
          return;
        }
        if (result is Ok<List<Song>> && _detail == null && _songs.isEmpty) {
          _songs = List<Song>.unmodifiable(result.value);
          _visible = math.min(
            math.max(_visible, math.min(pageSize, _songs.length)),
            _songs.length,
          );
          _listLoading = false;
          _safeNotify();
        }
      }),
    );

    final Result<PlaylistDetail> detailResult = await detailFuture;
    if (_disposed || generation != _generation) {
      return false;
    }
    _loading = false;
    _listLoading = false;
    if (detailResult is Err<PlaylistDetail>) {
      // 列表已经有一页时只把头部空着，不把整页打成错误页
      if (_songs.isEmpty) {
        _error = detailResult.error.message;
      }
      _safeNotify();
      return false;
    }

    final PlaylistDetail detail = (detailResult as Ok<PlaylistDetail>).value;
    _detail = detail;
    // detail 自带 ≤1000 首，比一页更全，直接当数据源；展示数量保持用户已经滚到的位置
    if (refresh || detail.songs.length >= _songs.length) {
      _songs = detail.songs;
      _visible = _visible == 0
          ? math.min(pageSize, _songs.length)
          : math.min(_visible, _songs.length);
    }
    _storeCache(playlistId, detail);
    _safeNotify();
    return true;
  }

  /// 下拉刷新：忽略缓存重拉；返回详情是否刷新成功，失败时保留旧内容。
  Future<bool> refresh() async {
    final int? id = _id;
    if (id == null) {
      return false;
    }
    return _runLoad(id, refresh: true);
  }

  /// 滚到底：本地还有就直接多展示 20 首，不够再拉一页
  Future<void> loadMore() async {
    // 刷新会整体替换列表。刷新中滚动触发的翻页如果立刻请求，offset 还属于旧列表，
    // 刷新返回后就会跳页；先等刷新结束，再基于新列表决定本地展开还是继续拉取。
    while (!_disposed) {
      final Future<bool>? loading = _loadFuture;
      if (loading == null) {
        break;
      }
      await loading;
    }
    if (_disposed || _loading || _loadingMore || !hasMore) {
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
    await _startMore(id, limit: pageSize, expandVisible: true);
  }

  Future<bool> _startMore(
    int playlistId, {
    required int limit,
    required bool expandVisible,
  }) {
    final Future<bool>? inFlight = _moreFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final Future<bool> future = _fetchMore(
      playlistId,
      limit: limit,
      expandVisible: expandVisible,
    );
    _moreFuture = future;
    // 不用 whenComplete：它返回的派生 Future 若无人监听，原请求失败时会多出未处理异常
    unawaited(
      future.then(
        (_) {
          if (identical(_moreFuture, future)) {
            _moreFuture = null;
          }
        },
        onError: (Object error, StackTrace stack) {
          if (identical(_moreFuture, future)) {
            _moreFuture = null;
          }
        },
      ),
    );
    return future;
  }

  Future<bool> _fetchMore(
    int playlistId, {
    required int limit,
    required bool expandVisible,
  }) async {
    final int generation = _generation;
    _loadingMore = true;
    _safeNotify();
    try {
      final Result<List<Song>> result = await _repo.playlistSongsPage(
        playlistId,
        offset: _songs.length,
        limit: limit,
      );
      if (_disposed || generation != _generation) {
        return false;
      }
      if (result is! Ok<List<Song>>) {
        return false;
      }
      final List<Song> incoming = result.value;
      if (incoming.isEmpty) {
        _reachedEnd = true;
        return true;
      }
      // 分页与「播放全部」可能先后拿到重叠的页：按歌曲 id 去重，offset 才不会越界重复
      final Set<int> known = _songs.map((Song song) => song.id).toSet();
      final List<Song> added = <Song>[];
      for (final Song song in incoming) {
        if (known.add(song.id)) {
          added.add(song);
        }
      }
      if (added.isEmpty) {
        // 整页都是已取过的歌：继续用同一个 offset 只会死循环
        _reachedEnd = true;
        return true;
      }
      _songs = List<Song>.unmodifiable(<Song>[..._songs, ...added]);
      if (expandVisible) {
        _visible = math.min(_visible + added.length, _songs.length);
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      // 新一代加载已经把 loadingMore 复位；旧请求回来不能覆盖新状态
      if (!_disposed && generation == _generation) {
        _loadingMore = false;
        _safeNotify();
      }
    }
  }

  /// 「播放全部」用：详情没到先等它，和分页共用 in-flight，并补齐到 trackCount。
  Future<List<Song>> ensureAllSongs() async {
    final int? id = _id;
    if (id == null) {
      return _songs;
    }
    while (!_disposed) {
      // 刷新期间旧详情仍在，不能拿它和旧 offset 去补全；等新列表落定后再计算缺口。
      final Future<bool>? loading = _loadFuture;
      if (loading != null) {
        await loading;
        continue;
      }
      final PlaylistDetail? detail = _detail;
      if (detail == null) {
        return _songs;
      }
      final int generation = _generation;
      while (!_disposed &&
          generation == _generation &&
          _songs.length < detail.trackCount) {
        final int before = _songs.length;
        final Future<bool>? inFlight = _moreFuture;
        final bool ok;
        if (inFlight != null) {
          ok = await inFlight;
        } else {
          ok = await _startMore(
            id,
            limit: detail.trackCount - _songs.length,
            expandVisible: false,
          );
        }
        if (_disposed) {
          return _songs;
        }
        if (generation != _generation) {
          break;
        }
        if (!ok || _songs.length == before) {
          return _songs;
        }
      }
      if (!_disposed && generation == _generation) {
        return _songs;
      }
    }
    return _songs;
  }

  /// 登录态变化时清空，单测之间也用它：收藏态与歌曲列表不能跨账号复用。
  static void clearCache() {
    _cache.clear();
  }

  /// 取命中并把该歌单移到 LRU 队尾；过期的条目顺手清掉，不再等到下次访问。
  static _CacheEntry? _takeCacheHit(int playlistId) {
    _removeExpired();
    final _CacheEntry? entry = _cache.remove(playlistId);
    if (entry != null) {
      _cache[playlistId] = entry;
    }
    return entry;
  }

  /// 刚加载的当前歌单放在队尾，超上限时从最旧的其他歌单开始淘汰。
  static void _storeCache(int playlistId, PlaylistDetail detail) {
    _removeExpired();
    _cache.remove(playlistId);
    _cache[playlistId] = _CacheEntry(detail, DateTime.now());
    while (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  static void _removeExpired() {
    _cache.removeWhere((_, _CacheEntry entry) => entry.isExpired);
  }

  @visibleForTesting
  static int get cacheLengthForTesting => _cache.length;

  /// 单测用：把现有缓存全部标记为已过期，避免真的等 2 分钟。
  @visibleForTesting
  static void expireCacheForTesting() {
    final DateTime expiredAt = DateTime.now().subtract(
      cacheTtl + const Duration(seconds: 1),
    );
    for (final int id in _cache.keys.toList()) {
      final _CacheEntry entry = _cache[id]!;
      _cache[id] = _CacheEntry(entry.detail, expiredAt);
    }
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
