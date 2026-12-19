import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/constants/app_constants.dart';
import 'package:neteasy_flutter/stores/playlist_detail_store.dart';
import 'package:neteasy_flutter/viewmodels/song.dart';

/// 歌单详情的两段式加载：详情（头部+最多 1000 首）和第一页（20 首）并行，
/// 谁先到先渲染；下拉刷新时旧内容要留着，列表不能闪骨架。
void main() {
  setUp(PlaylistDetailStore.clearCache);

  test('load：详情与第一页并行，先铺 20 首，滚动再本地展开', () async {
    final _Server server = _Server();
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));

    await store.load(100);

    expect(store.detail, isNotNull);
    expect(store.detail!.trackCount, 60);
    expect(store.songs, hasLength(60), reason: '详情自带完整列表，直接当数据源');
    expect(store.visibleCount, 20, reason: '首屏只展示一页，避免一口气渲染 60 行');
    expect(server.detailCount, 1);
    expect(server.pageCount, 1);

    await store.loadMore();
    expect(store.visibleCount, 40, reason: '本地还有就直接多展示 20 首，不再请求');
    expect(server.pageCount, 1);
  });

  test('refresh：刷新未完成时保留旧歌曲与头部，胶囊不会掉成文案', () async {
    final _Server server = _Server();
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);
    final int before = server.detailCount;

    final Future<void> refreshing = store.refresh();

    expect(store.songs, isNotEmpty, reason: '刷新过程中列表不能清空，否则骨架屏会闪');
    expect(store.detail, isNotNull, reason: '头部保留，分享/评论/收藏的数字不会退化成文字');

    await refreshing;
    expect(server.detailCount, before + 1, reason: '下拉刷新必须绕过 2 分钟缓存');
    expect(store.detail, isNotNull);
  });

  test('2 分钟缓存：同一歌单第二次进入不再请求', () async {
    final _Server server = _Server();
    await PlaylistDetailStore(_repo(server)).load(100);
    final int detailCount = server.detailCount;

    final PlaylistDetailStore second = PlaylistDetailStore(_repo(server));
    await second.load(100);

    expect(server.detailCount, detailCount);
    expect(second.detail, isNotNull);
  });

  test('缓存有 LRU 上限：命中移到队尾，新歌单只淘汰最旧的一条', () async {
    final _Server server = _Server();
    for (int id = 1; id <= PlaylistDetailStore.maxCacheEntries; id += 1) {
      await PlaylistDetailStore(_repo(server)).load(id);
    }
    expect(server.detailCount, PlaylistDetailStore.maxCacheEntries);
    expect(
      PlaylistDetailStore.cacheLengthForTesting,
      PlaylistDetailStore.maxCacheEntries,
    );

    // 1 命中后移到队尾，最旧的变成 2
    await PlaylistDetailStore(_repo(server)).load(1);
    expect(server.detailCount, PlaylistDetailStore.maxCacheEntries);

    await PlaylistDetailStore(_repo(server)).load(99);
    expect(server.detailCount, PlaylistDetailStore.maxCacheEntries + 1);
    expect(
      PlaylistDetailStore.cacheLengthForTesting,
      PlaylistDetailStore.maxCacheEntries,
    );

    await PlaylistDetailStore(_repo(server)).load(1);
    expect(
      server.detailCount,
      PlaylistDetailStore.maxCacheEntries + 1,
      reason: '1 刚命中过，不能被新歌单挤掉',
    );
    await PlaylistDetailStore(_repo(server)).load(2);
    expect(
      server.detailCount,
      PlaylistDetailStore.maxCacheEntries + 2,
      reason: '2 是最旧的，已被淘汰',
    );
  });

  test('TTL 过期项在访问缓存时清掉，不占 LRU 名额', () async {
    final _Server server = _Server();
    await PlaylistDetailStore(_repo(server)).load(1);
    await PlaylistDetailStore(_repo(server)).load(2);
    PlaylistDetailStore.expireCacheForTesting();
    expect(PlaylistDetailStore.cacheLengthForTesting, 2);

    await PlaylistDetailStore(_repo(server)).load(3);
    expect(
      PlaylistDetailStore.cacheLengthForTesting,
      1,
      reason: '两个过期条目先被清掉，只剩刚加载的 3',
    );
    expect(server.detailCount, 3);

    await PlaylistDetailStore(_repo(server)).load(1);
    expect(server.detailCount, 4, reason: '过期项不会命中');
  });
  test('refresh 成功后仍停在下拉前滚到的位置，不会缩回第一页', () async {
    final _Server server = _Server();
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);
    await store.loadMore();
    expect(store.visibleCount, 40);

    final bool ok = await store.refresh();

    expect(ok, isTrue);
    expect(store.songs, hasLength(60));
    expect(store.visibleCount, 40, reason: '刷新只换数据，不能把用户已展开的 40 首缩回 20 首');
  });

  test('翻页在途时刷新：旧翻页回来不会卡死 loadingMore，之后还能继续翻页', () async {
    final _Server server = _Server()..embedded = 20;
    final Completer<void> moreGate = Completer<void>();
    server.before = (RequestOptions options) async {
      if (options.path.contains('playlist/track/all') &&
          '${options.queryParameters['offset']}' == '20') {
        await moreGate.future;
      }
    };
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);
    expect(store.songs, hasLength(20));
    expect(store.visibleCount, 20);

    final Future<void> oldMore = store.loadMore();
    await _waitUntil(
      () => server.requests.any(
        (RequestOptions o) =>
            o.path.contains('playlist/track/all') &&
            '${o.queryParameters['offset']}' == '20',
      ),
      reason: '旧翻页请求应先发出去并卡在 gate 上',
    );
    expect(store.loadingMore, isTrue);

    final bool refreshed = await store.refresh();
    expect(refreshed, isTrue);
    expect(store.loadingMore, isFalse, reason: '新一轮加载不能继承上一轮在途翻页的 loading 标记');

    // 旧代次的翻页晚到：数据必须丢弃，loadingMore 也不能被它重新改写
    moreGate.complete();
    await oldMore;
    expect(store.songs, hasLength(20), reason: '旧代的翻页结果不能追加到刷新后的数据源');
    expect(store.loadingMore, isFalse);

    await store.loadMore();
    expect(store.loadingMore, isFalse);
    expect(store.songs, hasLength(40));
    expect(store.visibleCount, 40);
  });

  test('播放全部先等详情到齐，再按缺少的数量补全并复用分页请求', () async {
    final _Server server = _Server()..embedded = 20;
    final Completer<void> detailGate = Completer<void>();
    server.before = (RequestOptions options) async {
      if (options.path.contains('playlist/detail')) {
        await detailGate.future;
      }
    };
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));

    final Future<void> loading = store.load(100);
    await _waitUntil(() => store.songs.length == 20, reason: '先到的一页歌曲应已铺上');
    expect(store.detail, isNull);

    // 详情还没回来时点播放全部：不能拿着这一页 20 首就去放
    final Future<List<Song>> allFuture = store.ensureAllSongs();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(server.pageRequests.where((r) => r.offset > 0), isEmpty);

    detailGate.complete();
    await loading;
    final List<Song> songs = await allFuture.timeout(
      const Duration(seconds: 2),
    );
    expect(songs, hasLength(60));
    expect(store.songs, hasLength(60));
    expect(
      store.songs.map((Song s) => s.id).toSet(),
      hasLength(60),
      reason: '补全时不能有重复歌曲',
    );
    final requests = server.pageRequests.skip(1).toList();
    expect(requests.first.offset, 20);
    expect(
      requests.first.limit,
      40,
      reason: '一次补到 trackCount，不要从 offset 20 只拉 20 首来回循环',
    );
  });

  test('分页在途时点播放全部：共用在途请求，余下歌曲按新 offset 补齐', () async {
    final _Server server = _Server()..embedded = 20;
    final Completer<void> moreGate = Completer<void>();
    server.before = (RequestOptions options) async {
      if (options.path.contains('playlist/track/all') &&
          '${options.queryParameters['offset']}' == '20') {
        await moreGate.future;
      }
    };
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);

    final Future<void> more = store.loadMore();
    await _waitUntil(
      () => server.requests.any(
        (RequestOptions o) =>
            o.path.contains('playlist/track/all') &&
            '${o.queryParameters['offset']}' == '20',
      ),
      reason: '分页请求应已发出',
    );
    final Future<List<Song>> all = store.ensureAllSongs();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    moreGate.complete();
    await more;
    final List<Song> songs = await all.timeout(const Duration(seconds: 2));

    expect(songs, hasLength(60));
    expect(store.songs.map((Song s) => s.id).toSet(), hasLength(60));
    final List<({int limit, int offset})> later = server.pageRequests
        .where((r) => r.offset > 0)
        .toList();
    expect(
      later.map((r) => r.offset).toList(),
      <int>[20, 40],
      reason:
          '在途的 offset 20 只取回 20 首，补全必须共用它，再按新 offset 取剩余 20 首，不能重发 offset 20',
    );
    expect(later.first.limit, 20, reason: '已经在途的请求不能被改成 limit 40');
    expect(later.last.limit, 20, reason: '前一个请求回来后只剩 20 首，按实际缺口请求');
    expect(store.loadingMore, isFalse);
  });

  test('刷新未完成时滚到底：先等刷新，再按新列表继续翻页，不跳页也不漏歌', () async {
    final _Server server = _Server()..embedded = 20;
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);
    await store.loadMore();
    expect(store.visibleCount, 40);

    final Completer<void> refreshGate = Completer<void>();
    server.before = (RequestOptions options) async {
      if (options.path.contains('playlist/detail')) {
        await refreshGate.future;
      }
    };
    final Future<bool> refreshing = store.refresh();
    await _waitUntil(
      () =>
          server.requests
              .where((o) => o.path.contains('playlist/detail'))
              .length ==
          2,
      reason: '下拉刷新应已发出并卡在 gate 上',
    );

    // 刷新未返回时用户滚到底：不能拿刷新前的 40 个 offset 发分页
    final Future<void> more = store.loadMore();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      server.pageRequests.where((r) => r.offset > 0).map((r) => r.offset),
      <int>[20],
      reason: '刷新期间只应存在刷新前已经完成的 offset 20，不能发出旧列表的 offset 40',
    );

    refreshGate.complete();
    expect(await refreshing, isTrue);
    await more.timeout(const Duration(seconds: 2));

    expect(store.visibleCount, 40);
    expect(store.songs.map((Song s) => s.id).toList(), <int>[
      for (int i = 0; i < 40; i += 1) 1000 + i,
    ], reason: '刷新把详情缩回 20 首后，挂起的翻页必须从 offset 20 接着取');

    await store.loadMore();
    expect(store.visibleCount, 60);
    expect(store.songs.map((Song s) => s.id).toSet(), hasLength(60));
  });

  test('刷新未完成时点播放全部：等新列表落定后按缺口补全', () async {
    final _Server server = _Server()..embedded = 20;
    final PlaylistDetailStore store = PlaylistDetailStore(_repo(server));
    await store.load(100);

    final Completer<void> refreshGate = Completer<void>();
    server.before = (RequestOptions options) async {
      if (options.path.contains('playlist/detail')) {
        await refreshGate.future;
      }
    };
    final Future<bool> refreshing = store.refresh();
    await _waitUntil(
      () =>
          server.requests
              .where((o) => o.path.contains('playlist/detail'))
              .length ==
          2,
      reason: '下拉刷新应已发出并卡在 gate 上',
    );

    final Future<List<Song>> allFuture = store.ensureAllSongs();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      server.pageRequests.where((r) => r.offset > 0),
      isEmpty,
      reason: '刷新没完成前不能先用旧详情和旧 offset 去补全',
    );

    refreshGate.complete();
    expect(await refreshing, isTrue);
    final List<Song> songs = await allFuture.timeout(
      const Duration(seconds: 2),
    );
    expect(songs, hasLength(60));
    expect(songs.map((Song s) => s.id).toSet(), <int>{
      for (int i = 0; i < 60; i += 1) 1000 + i,
    });
    final List<({int offset, int limit})> later = server.pageRequests
        .where((r) => r.offset > 0)
        .toList();
    expect(later.map((r) => r.offset), <int>[20]);
    expect(later.single.limit, 40);
    expect(store.loadingMore, isFalse);
  });
}

class _Server {
  int detailCount = 0;
  int pageCount = 0;
  int total = 60;
  int? embedded;
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<({int offset, int limit})> pageRequests =
      <({int offset, int limit})>[];
  Future<void> Function(RequestOptions options)? before;

  ResponseBody handle(RequestOptions options) {
    if (options.path.contains('playlist/detail')) {
      detailCount += 1;
      return _json(200, <String, dynamic>{
        'code': 200,
        'playlist': <String, dynamic>{
          'id': 100,
          'name': '测试歌单',
          'coverImgUrl': 'https://p1.music.126.net/cover.jpg',
          'specialType': 0,
          'trackCount': total,
          'cloudTrackCount': 0,
          'tracks': <dynamic>[
            for (int i = 0; i < (embedded ?? total); i += 1) _song(i),
          ],
          'trackIds': <dynamic>[
            for (int i = 0; i < total; i += 1) <String, dynamic>{'id': i},
          ],
        },
        'privileges': <dynamic>[],
      });
    }
    if (options.path.contains('playlist/track/all')) {
      pageCount += 1;
      final int offset =
          int.tryParse('${options.queryParameters['offset'] ?? 0}') ?? 0;
      final int limit =
          int.tryParse('${options.queryParameters['limit'] ?? 20}') ?? 20;
      pageRequests.add((offset: offset, limit: limit));
      final int end = (offset + limit).clamp(0, total);
      return _json(200, <String, dynamic>{
        'code': 200,
        'songs': <dynamic>[for (int i = offset; i < end; i += 1) _song(i)],
        'privileges': <dynamic>[],
      });
    }
    return _json(404, <String, dynamic>{'code': 404});
  }
}

Map<String, dynamic> _song(int i) {
  return <String, dynamic>{
    'id': 1000 + i,
    'name': '歌$i',
    'dt': 200000,
    'al': <String, dynamic>{
      'name': '专辑$i',
      'picUrl': 'https://p1.music.126.net/song$i.jpg',
    },
    'ar': <Map<String, dynamic>>[
      <String, dynamic>{'name': '歌手$i'},
    ],
  };
}

ResponseBody _json(int status, Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

NcmRepository _repo(_Server server) {
  return NcmRepository(
    ApiClient(
      dio: Dio(
        BaseOptions(
          baseUrl: AppConstants.backendBaseUrl,
          validateStatus: (int? status) => status != null,
        ),
      )..httpClientAdapter = _FakeAdapter(server),
    ),
  );
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.server);

  final _Server server;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    server.requests.add(options);
    final Future<void> Function(RequestOptions options)? before = server.before;
    if (before != null) {
      await before(options);
    }
    return server.handle(options);
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _waitUntil(bool Function() done, {required String reason}) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等待超时：$reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
