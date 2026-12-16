import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/feed_comment_store.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/feed_comment.dart';
import 'package:neteasy_flutter/viewmodels/feed_event.dart';

FeedComment comment(int id) => FeedComment(
  id: id,
  user: FeedUser(uid: id, nickname: '用户$id'),
  content: '第 $id 条',
  likedCount: id,
);

/// 只实现评论接口，其余成员交给 `Fake` 兜底。
class _FakeRepo extends Fake implements NcmRepository {
  final List<({int limit, int offset})> calls = <({int limit, int offset})>[];

  /// 一共 45 条，每页 20 条
  static const int totalComments = 45;

  Future<Result<FeedCommentPage>> Function(int offset) onComments =
      (int offset) async {
        final int end = offset + 20 > totalComments
            ? totalComments
            : offset + 20;
        return Ok<FeedCommentPage>(
          FeedCommentPage(
            total: totalComments,
            comments: <FeedComment>[
              for (int i = offset; i < end; i++) comment(i + 1),
            ],
            more: end < totalComments,
          ),
        );
      };

  /// 每次请求是否带 `refresh`（下拉刷新强制绕过后端缓存）
  final List<bool> refreshFlags = <bool>[];

  @override
  Future<Result<FeedCommentPage>> eventComments(
    String threadId, {
    int limit = 20,
    int offset = 0,
    bool refresh = false,
  }) {
    calls.add((limit: limit, offset: offset));
    refreshFlags.add(refresh);
    return onComments(offset);
  }
}

void main() {
  late _FakeRepo repo;

  setUp(() {
    repo = _FakeRepo();
    FeedCommentStore.clearCache();
    FeedCommentStore.cacheTtl = const Duration(minutes: 2);
  });

  tearDown(() {
    FeedCommentStore.clearCache();
    FeedCommentStore.cacheTtl = const Duration(minutes: 2);
  });

  test('首屏加载：拿总数与第一页，hasMore 来自响应', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');

    await store.load();

    expect(repo.calls.single, (limit: 20, offset: 0));
    expect(store.comments, hasLength(20));
    expect(store.total, 45);
    expect(store.hasMore, isTrue);
    expect(store.loading, isFalse);
    expect(store.error, isNull);

    store.dispose();
  });

  test('加载更多：带已有条数当 offset，结果追加而不是覆盖', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');
    await store.load();
    final int firstPageLength = store.comments.length;

    await store.loadMore();

    expect(repo.calls.last.offset, firstPageLength);
    expect(store.comments, hasLength(40));
    expect(store.comments.last.id, 40);
    // 第三页（40 之后还有 5 条）才会让 more 变 false
    expect(store.hasMore, isTrue);

    await store.loadMore();
    expect(store.comments, hasLength(45));
    expect(store.hasMore, isFalse);

    store.dispose();
  });

  test('加载更多失败：已有列表不丢，错误单独记，可以重试', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');
    await store.load();
    repo.onComments = (int offset) async =>
        Err<FeedCommentPage>(AppError('超时'));

    await store.loadMore();

    expect(store.comments, hasLength(20), reason: '不能把列表换成错误页');
    expect(store.moreError, '超时');
    expect(store.error, isNull, reason: '首屏错误与翻页错误要分开');
    expect(store.hasMore, isTrue, reason: '还没到底，按钮要继续在');

    // 重试成功
    repo.onComments = (int offset) async => Ok<FeedCommentPage>(
      FeedCommentPage(
        total: 45,
        comments: <FeedComment>[comment(offset + 1)],
        more: false,
      ),
    );
    await store.loadMore();
    expect(store.moreError, isNull);
    expect(store.comments, hasLength(21));

    store.dispose();
  });

  test('首屏失败记在 error 上，empty 不成立（要显示重试而不是空态）', () async {
    repo.onComments = (int offset) async =>
        Err<FeedCommentPage>(AppError('网络错误'));
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');

    await store.load();

    expect(store.error, '网络错误');
    expect(store.isEmpty, isFalse);
    expect(store.comments, isEmpty);

    store.dispose();
  });

  test('热评与最新评论按楼层合并：子评论挂到主评论下，重复 id 只留一条', () async {
    final FeedComment root1 = FeedComment(
      id: 1,
      user: const FeedUser(uid: 1, nickname: '甲'),
      content: '主1',
      likedCount: 20,
    );
    final FeedComment root2 = FeedComment(
      id: 2,
      user: const FeedUser(uid: 2, nickname: '乙'),
      content: '主2',
    );
    final FeedComment reply = FeedComment(
      id: 3,
      user: const FeedUser(uid: 3, nickname: '丙'),
      content: '回1',
      parentId: 1,
    );
    repo.onComments = (int offset) async => Ok<FeedCommentPage>(
      FeedCommentPage(
        total: 2,
        hotComments: <FeedComment>[root1],
        comments: <FeedComment>[root1, root2, reply],
      ),
    );
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');
    await store.load();

    expect(store.hotComments, hasLength(1));
    expect(store.threads.map((CommentThread t) => t.root.id), <int>[1, 2]);
    expect(store.threads.first.replies.map((FeedComment c) => c.id), <int>[3]);

    store.dispose();
  });

  test('进页命中未过期缓存不重复请求；refresh 强制刷新并写回缓存', () async {
    final FeedCommentStore first = FeedCommentStore(repo, threadId: 't1');
    await first.load();
    expect(repo.calls, hasLength(1));
    expect(repo.refreshFlags, <bool>[false]);
    first.dispose();

    // 再次进入同一动态：构造函数已经铺上缓存，load 不再发请求
    final FeedCommentStore second = FeedCommentStore(repo, threadId: 't1');
    expect(second.comments, hasLength(20));
    await second.load();
    expect(repo.calls, hasLength(1), reason: '2 分钟内不重复拉评论');
    expect(second.refreshing, isFalse);

    // 下拉刷新：带 refresh 绕过缓存，结果覆盖并写回
    repo.onComments = (int offset) async => Ok<FeedCommentPage>(
      FeedCommentPage(
        total: 45,
        comments: <FeedComment>[comment(99)],
        more: true,
      ),
    );
    final bool ok = await second.refresh();
    expect(ok, isTrue);
    expect(repo.calls, hasLength(2));
    expect(repo.refreshFlags, <bool>[false, true]);
    expect(second.comments.single.id, 99);

    // 刷新后的缓存对新 store 生效
    final FeedCommentStore third = FeedCommentStore(repo, threadId: 't1');
    expect(third.comments.single.id, 99);
    await third.load();
    expect(repo.calls, hasLength(2));

    second.dispose();
    third.dispose();
  });

  test('缓存过期：先铺旧内容，load 在后台静默重拉', () async {
    final FeedCommentStore first = FeedCommentStore(repo, threadId: 't1');
    await first.load();
    first.dispose();

    FeedCommentStore.cacheTtl = Duration.zero;
    final FeedCommentStore second = FeedCommentStore(repo, threadId: 't1');
    expect(second.comments, hasLength(20), reason: '过期也先展示旧内容');
    await second.load();
    expect(repo.calls, hasLength(2), reason: '过期后重新请求');

    second.dispose();
  });

  test('刷新失败保留已有列表，返回 false', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: 't1');
    await store.load();
    repo.onComments = (int offset) async =>
        Err<FeedCommentPage>(AppError('超时'));

    final bool ok = await store.refresh();

    expect(ok, isFalse);
    expect(store.comments, hasLength(20), reason: '失败不能清空已有评论');
    expect(store.error, isNull, reason: '已有内容时不当整页错误');
    expect(store.refreshing, isFalse);
    store.dispose();
  });

  test('缓存超过上限淘汰最旧条目', () async {
    for (int i = 0; i < FeedCommentStore.maxCacheEntries + 2; i++) {
      final FeedCommentStore store = FeedCommentStore(repo, threadId: 't$i');
      await store.load();
      store.dispose();
    }

    expect(FeedCommentStore.cacheCount, FeedCommentStore.maxCacheEntries);
    expect(FeedCommentStore.isCached('t0'), isFalse, reason: '最旧的条目被淘汰');
    expect(
      FeedCommentStore.isCached('t${FeedCommentStore.maxCacheEntries + 1}'),
      isTrue,
      reason: '最新写入的条目保留',
    );
  });

  test('threadId 为空时不发请求', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: '');

    await store.load();
    await store.loadMore();

    expect(repo.calls, isEmpty);

    store.dispose();
  });
}
