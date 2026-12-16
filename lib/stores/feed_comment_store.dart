import 'package:flutter/foundation.dart';

import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/feed_comment.dart';

/// 动态详情的评论列表（`/comment/event?threadId=`）。
///
/// 分页、加载态、错误都在这里，页面只排版。之前这些全在
/// `EventDetailPage` 的 State 里，页面既发请求又管状态，和首页/每日推荐的
/// 「store 管数据、页面管编排」不一致。
///
/// 一页 [pageSize] 条；是否还有下一页看响应的 `more`。
///
/// 进页先读进程内缓存：同一 threadId 在 [cacheTtl] 内再次进入直接展示，
/// 过期时也先铺旧内容再静默刷新；下拉刷新走 [refresh] 绕过后端缓存。
class FeedCommentStore extends ChangeNotifier {
  FeedCommentStore(this._repo, {required this.threadId}) {
    final _CommentCacheEntry? entry = _cache[threadId];
    if (entry != null) {
      _page = entry.page;
      _cacheFresh = !entry.isExpired(DateTime.now());
    }
  }

  static const int pageSize = 20;

  /// 与后端 GET 缓存对齐（2 分钟）：没过期就直接复用，不再发请求
  @visibleForTesting
  static Duration cacheTtl = const Duration(minutes: 2);

  /// 进程内最多保留多少条动态的评论缓存；超出时淘汰最久未更新的
  static const int maxCacheEntries = 20;

  static final Map<String, _CommentCacheEntry> _cache =
      <String, _CommentCacheEntry>{};

  /// 登录态变化时清空：缓存里带着点赞状态，不能跨账号复用。
  static void clearCache() => _cache.clear();

  @visibleForTesting
  static bool isCached(String threadId) => _cache.containsKey(threadId);

  @visibleForTesting
  static int get cacheCount => _cache.length;

  static void _writeCache(String threadId, FeedCommentPage page) {
    final DateTime now = DateTime.now();
    // 过期项没有复用价值，写入时顺手清掉，避免长会话里越积越多
    _cache.removeWhere(
      (String _, _CommentCacheEntry entry) => entry.isExpired(now),
    );
    _cache[threadId] = _CommentCacheEntry(page, now);
    while (_cache.length > maxCacheEntries) {
      String? oldestKey;
      DateTime? oldestAt;
      _cache.forEach((String key, _CommentCacheEntry entry) {
        if (oldestAt == null || entry.savedAt.isBefore(oldestAt!)) {
          oldestAt = entry.savedAt;
          oldestKey = key;
        }
      });
      if (oldestKey == null) {
        break;
      }
      _cache.remove(oldestKey);
    }
  }

  final NcmRepository _repo;
  final String threadId;

  FeedCommentPage? _page;
  bool _loading = false;
  bool _loadingMore = false;
  bool _refreshing = false;
  bool _cacheFresh = false;
  String? _error;

  /// 「加载更多」失败单独记：不能把已经拿到的列表整块换成错误页
  String? _moreError;

  bool _disposed = false;

  /// 每次重新加载 +1：在途的「加载更多」回来发现代次变了就丢掉
  int _generation = 0;

  List<FeedComment> get comments => _page?.comments ?? const <FeedComment>[];

  /// 热评（排在最前面的一组）
  List<FeedComment> get hotComments =>
      _page?.hotComments ?? const <FeedComment>[];

  /// 展示用的楼层：热评在前、最新在后，子评论挂到对应的主评论下面。
  ///
  /// 两个列表里可能出现同一条，按评论 id 去重；找不到主评论的子评论
  /// 单独成一条，宁可多显示也不丢内容。
  List<CommentThread> get threads {
    final FeedCommentPage? page = _page;
    if (page == null) {
      return const <CommentThread>[];
    }
    final List<FeedComment> roots = <FeedComment>[];
    final List<FeedComment> replies = <FeedComment>[];
    final Set<int> seen = <int>{};
    for (final FeedComment comment in <FeedComment>[
      ...page.hotComments,
      ...page.comments,
    ]) {
      if (!seen.add(comment.id)) {
        continue;
      }
      if (comment.parentId == 0) {
        roots.add(comment);
      } else {
        replies.add(comment);
      }
    }
    final Map<int, List<FeedComment>> byParent = <int, List<FeedComment>>{};
    final Set<int> rootIds = roots.map((FeedComment c) => c.id).toSet();
    final List<FeedComment> orphans = <FeedComment>[];
    for (final FeedComment reply in replies) {
      if (rootIds.contains(reply.parentId)) {
        byParent.putIfAbsent(reply.parentId, () => <FeedComment>[]).add(reply);
      } else {
        orphans.add(reply);
      }
    }
    return <CommentThread>[
      for (final FeedComment root in roots)
        CommentThread(root: root, replies: byParent[root.id] ?? const []),
      for (final FeedComment orphan in orphans) CommentThread(root: orphan),
    ];
  }

  int get total => _page?.total ?? 0;

  bool get loading => _loading;

  bool get loadingMore => _loadingMore;

  /// 首屏加载失败的原因
  String? get error => _error;

  /// 「加载更多」失败的原因；列表仍在，按钮可重试
  String? get moreError => _moreError;

  bool get hasMore => _page?.more ?? false;

  /// 首屏加载完、没有错误也没有评论
  bool get isEmpty =>
      !_loading && _error == null && comments.isEmpty && hotComments.isEmpty;

  /// 正在刷新（下拉刷新或过期缓存静默重拉）
  bool get refreshing => _refreshing;

  /// 进详情页调：命中未过期缓存不发请求；过期缓存保留旧内容静默重拉。
  Future<void> load() async {
    if (threadId.isEmpty || _cacheFresh) {
      return;
    }
    await _fetch(forceRemote: false);
  }

  /// 下拉刷新：强制带时间戳绕过后端缓存，成功写回进程内缓存。
  ///
  /// 返回是否成功；失败保留已有内容，由页面弹提示。
  Future<bool> refresh() => _fetch(forceRemote: true);

  Future<bool> _fetch({required bool forceRemote}) async {
    if (threadId.isEmpty) {
      return false;
    }
    final int generation = ++_generation;
    final bool hasContent = _page != null;
    _loading = !hasContent;
    _refreshing = true;
    _loadingMore = false;
    _error = null;
    _moreError = null;
    _notify();
    final Result<FeedCommentPage> result = await _repo.eventComments(
      threadId,
      limit: pageSize,
      refresh: forceRemote,
    );
    if (_disposed || generation != _generation) {
      return false;
    }
    _loading = false;
    _refreshing = false;
    bool ok = false;
    switch (result) {
      case Ok(:final FeedCommentPage value):
        _page = value;
        _cacheFresh = true;
        _writeCache(threadId, value);
        _error = null;
        ok = true;
      case Err(:final AppError error):
        // 已有旧内容时刷新失败不清列表；只有首屏无内容才报整块错误
        if (!hasContent) {
          _error = error.message;
        }
    }
    _notify();
    return ok;
  }

  /// 追加下一页。正在加载、没有下一页、或线程 id 为空时是空操作。
  Future<void> loadMore() async {
    if (threadId.isEmpty ||
        _loading ||
        _refreshing ||
        _loadingMore ||
        !hasMore) {
      return;
    }
    final int generation = _generation;
    _loadingMore = true;
    _moreError = null;
    _notify();
    final Result<FeedCommentPage> result = await _repo.eventComments(
      threadId,
      limit: pageSize,
      offset: comments.length,
    );
    if (_disposed || generation != _generation) {
      return;
    }
    _loadingMore = false;
    switch (result) {
      case Ok(:final FeedCommentPage value):
        final FeedCommentPage merged = FeedCommentPage(
          // 后端偶尔不给 total，不要把已有的数字冲成 0
          total: value.total == 0 ? (_page?.total ?? 0) : value.total,
          hotComments: _page?.hotComments ?? const <FeedComment>[],
          comments: <FeedComment>[
            ...comments,
            ...value.comments.where(
              (FeedComment c) =>
                  !comments.any((FeedComment old) => old.id == c.id),
            ),
          ],
          more: value.more,
        );
        _page = merged;
        _cacheFresh = true;
        _writeCache(threadId, merged);
      case Err(:final AppError error):
        _moreError = error.message;
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

class _CommentCacheEntry {
  const _CommentCacheEntry(this.page, this.savedAt);

  final FeedCommentPage page;
  final DateTime savedAt;

  bool isExpired(DateTime now) =>
      now.difference(savedAt) >= FeedCommentStore.cacheTtl;
}
