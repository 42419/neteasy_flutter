import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/pages/follow/event_detail_page.dart';
import 'package:neteasy_flutter/stores/feed_comment_store.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/theme/app_theme.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/feed_comment.dart';
import 'package:neteasy_flutter/viewmodels/feed_event.dart';
import 'package:provider/provider.dart';

FeedEvent _event() {
  return FeedEvent(
    id: 1,
    type: FeedEvent.typeText,
    timeMs: DateTime(2026, 12, 16, 12).millisecondsSinceEpoch,
    user: const FeedUser(uid: 1, nickname: '云音乐用户'),
    text: '短动态',
    commentCount: 12,
    threadId: 'event-detail-test-thread',
  );
}

FeedComment _comment(int id) {
  return FeedComment(
    id: id,
    user: FeedUser(uid: id, nickname: '用户$id'),
    content: '评论内容 $id',
    likedCount: id,
  );
}

Result<FeedCommentPage> _commentsPage() {
  return Ok<FeedCommentPage>(
    FeedCommentPage(
      total: 12,
      comments: <FeedComment>[for (int i = 1; i <= 12; i++) _comment(i)],
    ),
  );
}

class _FakeApi extends Fake implements ApiClient {}

class _FakeRepo extends Fake implements NcmRepository {
  _FakeRepo(this._onComments);

  final Future<Result<FeedCommentPage>> Function() _onComments;

  @override
  Future<Result<FeedCommentPage>> eventComments(
    String threadId, {
    int limit = 20,
    int offset = 0,
    bool refresh = false,
  }) => _onComments();
}

Widget _host(_FakeRepo repo, {required bool openAtComments}) {
  final SessionStore session = SessionStore(repo, _FakeApi());
  addTearDown(session.dispose);
  return MultiProvider(
    providers: [
      Provider<NcmRepository>.value(value: repo),
      ChangeNotifierProvider<SessionStore>.value(value: session),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: EventDetailPage(event: _event(), openAtComments: openAtComments),
    ),
  );
}

ScrollableState _scrollState(WidgetTester tester) {
  return tester.state<ScrollableState>(
    find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    ),
  );
}

void main() {
  setUp(FeedCommentStore.clearCache);
  tearDown(FeedCommentStore.clearCache);

  testWidgets('从评论入口打开：等评论加载完再平滑滚到评论区', (WidgetTester tester) async {
    final Completer<Result<FeedCommentPage>> pending =
        Completer<Result<FeedCommentPage>>();
    final _FakeRepo repo = _FakeRepo(() => pending.future);

    await tester.pumpWidget(_host(repo, openAtComments: true));
    await tester.pump();
    expect(_scrollState(tester).position.pixels, 0);
    expect(find.text('评论 12'), findsOneWidget);

    pending.complete(_commentsPage());
    await tester.pump(); // 处理 store 的加载结果并标脏
    await tester.pump(); // 重建列表，帧尾启动滚动动画
    await tester.pump(const Duration(milliseconds: 100));
    final double middle = _scrollState(tester).position.pixels;
    expect(middle, greaterThan(0), reason: '评论出来后应开始滚动');

    await tester.pumpAndSettle();
    final double end = _scrollState(tester).position.pixels;
    expect(end, greaterThan(middle), reason: '滚动应有过程，不是瞬间跳到底');
    expect(find.text('评论 12'), findsOneWidget);
    expect(tester.getTopLeft(find.text('评论 12')).dy, lessThan(150));
    expect(tester.takeException(), isNull);
  });

  testWidgets('底栏点评论：加载中先等，加载完再滚动', (WidgetTester tester) async {
    final Completer<Result<FeedCommentPage>> pending =
        Completer<Result<FeedCommentPage>>();
    final _FakeRepo repo = _FakeRepo(() => pending.future);

    await tester.pumpWidget(_host(repo, openAtComments: false));
    final Finder commentIcon = find.byWidgetPredicate(
      (Widget widget) =>
          widget is SvgPicture &&
          '${widget.bytesLoader}'.contains('assets/icons/comment.svg'),
    );
    expect(commentIcon, findsOneWidget);
    await tester.tap(commentIcon);
    await tester.pump();
    expect(_scrollState(tester).position.pixels, 0);

    pending.complete(_commentsPage());
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_scrollState(tester).position.pixels, greaterThan(0));
    expect(find.text('评论 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
