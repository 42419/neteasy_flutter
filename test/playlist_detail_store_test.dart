import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/constants/app_constants.dart';
import 'package:neteasy_flutter/stores/playlist_detail_store.dart';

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
}

class _Server {
  int detailCount = 0;
  int pageCount = 0;
  int total = 60;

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
          'tracks': <dynamic>[for (int i = 0; i < total; i += 1) _song(i)],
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
      )..httpClientAdapter = _FakeAdapter(server.handle),
    ),
  );
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}
