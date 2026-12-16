import 'package:flutter/foundation.dart';

import '../utils/result.dart';
import '../viewmodels/feed_comment.dart';
import '../viewmodels/feed_event.dart';
import '../viewmodels/home_block.dart';
import '../viewmodels/home_entry.dart';
import '../viewmodels/playlist.dart';
import '../viewmodels/playlist_detail.dart';
import '../viewmodels/rank.dart';
import '../viewmodels/search.dart';
import '../viewmodels/song.dart';
import '../viewmodels/song_url.dart';
import '../viewmodels/user_profile.dart';
import 'api_client.dart';
import 'ncm_endpoints.dart';
import 'ncm_mapper.dart';

/// 网易云数据仓库：只调用后端已实现的路由，返回 `Result`，不抛裸异常。
///
/// 后端没有的接口不在这里做假实现，占位由页面层处理。
class NcmRepository {
  const NcmRepository(this._api);

  final ApiClient _api;

  /// 带时间戳绕过后端的 GET 缓存（二维码状态这类接口必须实时）
  String get _stamp => DateTime.now().millisecondsSinceEpoch.toString();

  // ---------- 首页 ----------

  /// 首页顶部入口卡（`/homepage/dragon/ball`）。
  ///
  /// 需要登录态，游客返回空数组；调用方拿到空列表就用内置配置兜底。
  Future<Result<List<HomeEntry>>> homeEntries() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.homepageDragonBall,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toHomeEntries(value)),
        Err(:final AppError error) => Err<List<HomeEntry>>(error),
      };
    });
  }

  /// 首页区块（`/homepage/block/page`）：首页的推荐歌单、曲风、新歌新碟等
  /// 都在这个响应里按顺序返回，是首页主体的数据源。
  ///
  /// 后端对读接口缓存 2 分钟，[refresh] 为 true 时额外带时间戳绕过缓存。
  Future<Result<List<HomeBlock>>> homeBlocks({bool refresh = false}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.homepageBlock,
        <String, String>{
          'refresh': refresh ? 'true' : 'false',
          if (refresh) 'timestamp': _stamp,
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toHomeBlocks(value)),
        Err(:final AppError error) => Err<List<HomeBlock>>(error),
      };
    });
  }

  /// 用户的歌单（`/user/playlist`）：自建 + 收藏，第一个通常是「我喜欢的音乐」。
  Future<Result<List<Playlist>>> userPlaylists(int uid, {int limit = 30}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userPlaylist,
        <String, String>{'uid': '$uid', 'limit': '$limit'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          mapList<Playlist>(value['playlist'], toPlaylist),
        ),
        Err(:final AppError error) => Err<List<Playlist>>(error),
      };
    });
  }

  /// 排行榜（`/toplist`）。字段在不同版本里叫 `list` 或 `data`，都试一下。
  Future<Result<List<Rank>>> toplists({int limit = 10}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.toplist,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          mapList<Rank>(
            value['list'] ?? value['data'],
            toRank,
          ).take(limit).toList(growable: false),
        ),
        Err(:final AppError error) => Err<List<Rank>>(error),
      };
    });
  }

  /// 榜单前 N 首歌名（`/playlist/track/all`）：`/toplist` 的 `tracks` 是空的，
  /// 首页榜单卡下方的三首歌名只能单独取。只带 limit 时响应约 7KB，比详情接口轻得多。
  Future<Result<List<String>>> toplistTrackNames(int id, {int limit = 3}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.playlistTrackAll,
        <String, String>{'id': '$id', 'limit': '$limit'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          toTrackNames(value, limit: limit),
        ),
        Err(:final AppError error) => Err<List<String>>(error),
      };
    });
  }

  /// 每日推荐歌曲（`/recommend/songs`，需要登录）。
  ///
  /// [refresh] 对应页面上的「换一批」。**刷新靠 `afresh=true`，不是时间戳**：
  /// 每日推荐一天一批，光带 `timestamp` 只能绕过后端 2 分钟缓存，
  /// 上游照旧返回同一批，看起来就像按钮没反应。
  Future<Result<List<Song>>> dailySongs({bool refresh = false}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.recommendSongs,
        refresh
            ? <String, String>{'afresh': 'true', 'timestamp': _stamp}
            : null,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          mapList<Song>(
            value['data'] is Map
                ? (value['data'] as Map)['dailySongs']
                : value['songs'],
            toSong,
          ),
        ),
        Err(:final AppError error) => Err<List<Song>>(error),
      };
    });
  }

  // ---------- 登录 ----------

  /// 二维码 unikey（`/login/qr/key`）
  Future<Result<String>> qrKey() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.loginQrKey,
        <String, String>{'timestamp': _stamp},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          _readNested(value, 'unikey'),
        ),
        Err(:final AppError error) => Err<String>(error),
      };
    });
  }

  /// 二维码图片：后端返回 `data:image/png;base64,...` 的 data url（`/login/qr/create`）
  Future<Result<String>> qrImage(String key) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.loginQrCreate,
        <String, String>{'key': key, 'qrimg': 'true', 'timestamp': _stamp},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          _readNested(value, 'qrimg'),
        ),
        Err(:final AppError error) => Err<String>(error),
      };
    });
  }

  /// 轮询扫码状态（`/login/qr/check`），返回 801/800/802/803
  Future<Result<int>> qrCheck(String key) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.loginQrCheck,
        <String, String>{'key': key, 'timestamp': _stamp},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(asInt(value['code'])),
        Err(:final AppError error) => Err<int>(error),
      };
    });
  }

  /// 当前登录账号（`/user/account`）；游客返回 `Ok(null)`。
  ///
  /// 这里的 `account.id` 是真实 uid，用户详情、歌单列表都要用它。
  /// `/login/status` 不能用：登录后它返回的仍是设备游客 id，拿去查详情会 404。
  Future<Result<UserProfile?>> accountProfile() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userAccount,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toAccountProfile(value)),
        Err(:final AppError error) => Err<UserProfile?>(error),
      };
    });
  }

  // ---------- 我的 ----------

  /// 用户详情（`/user/detail/new`）：昵称、头像、签名、关注数、等级、听歌数。
  ///
  /// 和 `/login/status` 的区别：那个只回答「当前是谁」，这里带上「我的」页要展示的统计。
  Future<Result<UserProfile>> userDetailNew(int uid) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userDetailNew,
        <String, String>{'uid': '$uid'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => switch (toUserDetail(
          value,
          fallbackUid: uid,
        )) {
          final UserProfile profile => Ok(profile),
          null => const Err<UserProfile>(AppError('用户信息为空')),
        },
        Err(:final AppError error) => Err<UserProfile>(error),
      };
    });
  }

  /// 会员等级与 SVIP 状态（`/vip/info/v2`）
  Future<Result<({int level, bool svipActive})>> vipStatus() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.vipInfoV2,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toVipStatus(value)),
        Err(:final AppError error) => Err<({int level, bool svipActive})>(
          error,
        ),
      };
    });
  }

  /// 能佩戴的徽章数（`/user/medal`）
  ///
  /// 必须带 uid：不传时上游按「当前会话」查，拿到的是 499 用户信息获取失败。
  Future<Result<int>> badgeCount(int uid) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userMedal,
        <String, String>{'uid': '$uid'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toBadgeCount(value)),
        Err(:final AppError error) => Err<int>(error),
      };
    });
  }

  /// 累计听歌小时数（`/listen/data/total`，接口给秒）
  Future<Result<int>> listenHours() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.listenDataTotal,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toListenHours(value)),
        Err(:final AppError error) => Err<int>(error),
      };
    });
  }

  /// 创建 / 收藏的歌单数（`/user/subcount`）
  Future<Result<({int created, int collected})>> subcount() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userSubcount,
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toSubcount(value)),
        Err(:final AppError error) => Err<({int created, int collected})>(
          error,
        ),
      };
    });
  }

  /// 最近一周播放最多的一首（`/user/record?type=1`）。
  ///
  /// `type=1` 才是最近一周（weekData），`type=0` 是全部时间；「听歌排行」封面用前者。
  Future<Result<Song?>> weeklyTopSong(int uid) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userRecord,
        <String, String>{'uid': '$uid', 'type': '1'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toWeeklyTopSong(value)),
        Err(:final AppError error) => Err<Song?>(error),
      };
    });
  }

  // ---------- 关注 ----------

  /// 关注动态流（`/event`，需要登录）。
  ///
  /// 列表键是 **`event`（单数）**，和平铺的 `/user/event`（`events`）不一样，
  /// 按错键会永远拿到空列表。
  ///
  /// [lasttime] 是翻页游标：第一页不传，之后把上一页返回的值原样带回来。
  /// [refresh] 为 true 时额外带时间戳，绕过后端可能开着的读缓存（下拉刷新用）
  Future<Result<FeedPage>> followEvents({
    int pagesize = 20,
    int? lasttime,
    bool refresh = false,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.event,
        <String, String>{
          'pagesize': '$pagesize',
          if (lasttime != null && lasttime > 0) 'lasttime': '$lasttime',
          if (refresh) 'timestamp': _stamp,
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toFeedPage(value)),
        Err(:final AppError error) => Err<FeedPage>(error),
      };
    });
  }

  /// 关注列表（`/user/follow/mixed`，需要登录）：顶部头像条的人。
  ///
  /// `scene` 的 1 / 2 是「歌手 / 用户」，头像条两种都要，
  /// 所以固定用 0（全部），由页面按记录自己筛。
  Future<Result<List<FollowContact>>> followContacts({int size = 30}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.userFollowMixed,
        <String, String>{'scene': '0', 'size': '$size'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toFollowContacts(value)),
        Err(:final AppError error) => Err<List<FollowContact>>(error),
      };
    });
  }

  /// 动态的评论（`/comment/event`）。
  ///
  /// [threadId] 取自 `event.info.threadId`（形如 `A_EV_2_<动态id>_<用户id>`），
  /// 不是动态 id，不要混用。
  /// [refresh] 为 true 时带时间戳绕过后端 2 分钟读缓存（下拉刷新用）。
  Future<Result<FeedCommentPage>> eventComments(
    String threadId, {
    int limit = 20,
    int offset = 0,
    bool refresh = false,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.commentEvent,
        <String, String>{
          'threadId': threadId,
          'limit': '$limit',
          'offset': '$offset',
          if (refresh) 'timestamp': _stamp,
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toCommentPage(value)),
        Err(:final AppError error) => Err<FeedCommentPage>(error),
      };
    });
  }

  /// 听歌上报（`/scrobble`）：一首歌听完或被切走时调一次，带上**实际听了多少秒**。
  ///
  /// 服务端一次请求里会依次发 `startplay`（进「最近播放」）和 `play`（涨听歌计数），
  /// 所以同一首歌只能报一次。需要登录才有意义。
  Future<Result<void>> scrobble(int id, {int? sourceId, required int seconds}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.scrobble,
        <String, String>{
          'id': '$id',
          if (sourceId != null) 'sourceid': '$sourceId',
          'time': '$seconds',
        },
      );
      return switch (result) {
        Ok() => const Ok<void>(null),
        Err(:final AppError error) => Err<void>(error),
      };
    });
  }

  // ---------- 搜索 ----------

  /// 搜索框的默认词（`/search/default`）。
  Future<Result<SearchDefault>> searchDefault() {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.searchDefault,
        const <String, String>{},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => switch (toSearchDefault(
          value,
        )) {
          final SearchDefault found => Ok(found),
          null => const Err<SearchDefault>(AppError('暂无默认搜索词')),
        },
        Err(:final AppError error) => Err<SearchDefault>(error),
      };
    });
  }

  /// 输入时的联想（`/search/suggest/mobile`）：联想词带「听过」「热搜」「词」之类的标签。
  ///
  /// 注意参数名是 `keyword`；旧版联想接口的 `s` 在这个接口上会返回空体。
  Future<Result<List<SearchSuggestion>>> searchSuggest(String keyword) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.searchSuggestMobile,
        <String, String>{'keyword': keyword},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toSuggestions(value)),
        Err(:final AppError error) => Err<List<SearchSuggestion>>(error),
      };
    });
  }

  /// 「单曲」搜索结果（`/search/song/list/page`），分页：[offset] 是已经取过的条数。
  Future<Result<SearchSongPage>> searchSongs(
    String keyword, {
    int offset = 0,
    int limit = 30,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.searchSongListPage,
        <String, String>{
          'keyword': keyword,
          'offset': '$offset',
          'limit': '$limit',
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toSearchSongPage(value)),
        Err(:final AppError error) => Err<SearchSongPage>(error),
      };
    });
  }

  /// 「歌词」搜索结果（`/search/lyric`），分页同上。
  Future<Result<SearchLyricPage>> searchLyrics(
    String keyword, {
    int offset = 0,
    int limit = 30,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.searchLyric,
        <String, String>{
          'keyword': keyword,
          'offset': '$offset',
          'limit': '$limit',
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toSearchLyricPage(value)),
        Err(:final AppError error) => Err<SearchLyricPage>(error),
      };
    });
  }

  /// 歌单里的歌（`/playlist/track/all`）：取前 [limit] 首。搜索首页的榜单卡用。
  Future<Result<List<Song>>> playlistSongs(int id, {int limit = 20}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.playlistTrackAll,
        <String, String>{'id': '$id', 'limit': '$limit', 'offset': '0'},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(
          mapList<Song>(value['songs'], toSong),
        ),
        Err(:final AppError error) => Err<List<Song>>(error),
      };
    });
  }

  // ---------- 歌单详情 ----------

  /// 歌单详情（`/playlist/detail`）：头部字段 + 最多 1000 首（`tracks` 截断、
  /// `trackIds` 完整）。[refresh] 为 true 时带时间戳绕过后端 2 分钟缓存。
  Future<Result<PlaylistDetail>> playlistDetail(
    int id, {
    bool refresh = false,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.playlistDetail,
        <String, String>{'id': '$id', if (refresh) 'timestamp': _stamp},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => switch (toPlaylistDetail(
          value,
        )) {
          final PlaylistDetail detail => Ok(detail),
          null => const Err<PlaylistDetail>(AppError('歌单不存在')),
        },
        Err(:final AppError error) => Err<PlaylistDetail>(error),
      };
    });
  }

  /// 歌单歌曲页（`/playlist/track/all`）：每页 [limit] 首，避免大歌单一次拉全量。
  /// 列表滚到底、或「播放全部」要补全队列时调用。
  Future<Result<List<Song>>> playlistSongsPage(
    int id, {
    required int offset,
    int limit = 20,
    bool refresh = false,
  }) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.playlistTrackAll,
        <String, String>{
          'id': '$id',
          'offset': '$offset',
          'limit': '$limit',
          if (refresh) 'timestamp': _stamp,
        },
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => Ok(toPlaylistSongs(value)),
        Err(:final AppError error) => Err<List<Song>>(error),
      };
    });
  }

  // ---------- 播放 ----------

  /// 播放地址（`/song/url/v1`）。
  ///
  /// 地址有时效，播放前现取，不要缓存。没有地址（无版权、下架、VIP 且不能试听）
  /// 返回 Err。[level] 是期望音质，服务端按账号权限降档：
  /// standard / higher / exhigh（极高，320k）/ lossless …
  Future<Result<SongUrl>> songUrl(int id, {String level = 'exhigh'}) {
    return _guard(() async {
      final Result<Map<String, dynamic>> result = await _api.get(
        NcmEndpoints.songUrlV1,
        <String, String>{'id': '$id', 'level': level},
      );
      return switch (result) {
        Ok(:final Map<String, dynamic> value) => switch (toSongUrl(value)) {
          final SongUrl url => Ok(url),
          null => const Err<SongUrl>(AppError('暂时无法播放')),
        },
        Err(:final AppError error) => Err<SongUrl>(error),
      };
    });
  }

  /// 仓库层统一兜底：网络层已经返回 Result，这里再接住 mapper 的强转、
  /// 缺字段等异常，保证 UI 永远只处理 Ok / Err，不会收到裸异常。
  Future<Result<T>> _guard<T>(Future<Result<T>> Function() body) async {
    try {
      return await body();
    } catch (error, stackTrace) {
      debugPrint('数据解析失败：$error\n$stackTrace');
      return Err<T>(AppError('数据解析失败，请稍后重试', cause: error));
    }
  }

  /// 取 `data.<field>`，缺失时返回空串
  String _readNested(Map<String, dynamic> json, String field) {
    final Object? data = json['data'];
    if (data is Map) {
      final Object? value = data[field];
      if (value is String) {
        return value;
      }
    }
    return '';
  }
}
