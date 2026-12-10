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

  @override
  Future<Result<FeedCommentPage>> eventComments(
    String threadId, {
    int limit = 20,
    int offset = 0,
  }) {
    calls.add((limit: limit, offset: offset));
    return onComments(offset);
  }
}

void main() {
  late _FakeRepo repo;

  setUp(() => repo = _FakeRepo());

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

  test('threadId 为空时不发请求', () async {
    final FeedCommentStore store = FeedCommentStore(repo, threadId: '');

    await store.load();
    await store.loadMore();

    expect(repo.calls, isEmpty);

    store.dispose();
  });
}
