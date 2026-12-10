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
class FeedCommentStore extends ChangeNotifier {
  FeedCommentStore(this._repo, {required this.threadId});

  static const int pageSize = 20;

  final NcmRepository _repo;
  final String threadId;

  FeedCommentPage? _page;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  /// 「加载更多」失败单独记：不能把已经拿到的列表整块换成错误页
  String? _moreError;

  bool _disposed = false;

  /// 每次重新加载 +1：在途的「加载更多」回来发现代次变了就丢掉
  int _generation = 0;

  List<FeedComment> get comments => _page?.comments ?? const <FeedComment>[];

  int get total => _page?.total ?? 0;

  bool get loading => _loading;

  bool get loadingMore => _loadingMore;

  /// 首屏加载失败的原因
  String? get error => _error;

  /// 「加载更多」失败的原因；列表仍在，按钮可重试
  String? get moreError => _moreError;

  bool get hasMore => _page?.more ?? false;

  /// 首屏加载完、没有错误也没有评论
  bool get isEmpty => !_loading && _error == null && comments.isEmpty;

  Future<void> load() async {
    if (threadId.isEmpty) {
      return;
    }
    final int generation = ++_generation;
    _loading = true;
    _error = null;
    _moreError = null;
    _notify();
    final Result<FeedCommentPage> result = await _repo.eventComments(
      threadId,
      limit: pageSize,
    );
    if (_disposed || generation != _generation) {
      return;
    }
    _loading = false;
    switch (result) {
      case Ok(:final FeedCommentPage value):
        _page = value;
      case Err(:final AppError error):
        _error = error.message;
    }
    _notify();
  }

  /// 追加下一页。正在加载、没有下一页、或线程 id 为空时是空操作。
  Future<void> loadMore() async {
    if (threadId.isEmpty || _loading || _loadingMore || !hasMore) {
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
        _page = FeedCommentPage(
          // 后端偶尔不给 total，不要把已有的数字冲成 0
          total: value.total == 0 ? (_page?.total ?? 0) : value.total,
          comments: <FeedComment>[...comments, ...value.comments],
          more: value.more,
        );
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
