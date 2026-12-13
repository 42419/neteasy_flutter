/// 后端接口路径。只放路径，不带参数。
///
/// 为什么集中：这些字符串散在 `ncm_repository` 的 26 个方法里时，改一条路由
/// 只能靠全文搜索；对拍上游、排查 404 时也没法一眼看全。这里一张表看完。
///
/// 与后端 `src/module/` 的文件名一一对应（文件名把 `/` 换成 `_`）。
class NcmEndpoints {
  NcmEndpoints._();

  // ---------- 首页 ----------
  static const String homepageDragonBall = '/homepage/dragon/ball';
  static const String homepageBlock = '/homepage/block/page';
  static const String userPlaylist = '/user/playlist';
  static const String toplist = '/toplist';
  static const String playlistDetail = '/playlist/detail';
  static const String playlistTrackAll = '/playlist/track/all';
  static const String recommendSongs = '/recommend/songs';

  // ---------- 登录 ----------
  static const String loginQrKey = '/login/qr/key';
  static const String loginQrCreate = '/login/qr/create';
  static const String loginQrCheck = '/login/qr/check';

  // ---------- 我的 ----------
  static const String userAccount = '/user/account';
  static const String userDetailNew = '/user/detail/new';
  static const String vipInfoV2 = '/vip/info/v2';
  static const String userMedal = '/user/medal';
  static const String listenDataTotal = '/listen/data/total';
  static const String userSubcount = '/user/subcount';
  static const String userRecord = '/user/record';

  // ---------- 关注 ----------
  static const String event = '/event';
  static const String userFollowMixed = '/user/follow/mixed';
  static const String commentEvent = '/comment/event';

  // ---------- 搜索 ----------
  static const String searchDefault = '/search/default';
  static const String searchSuggestMobile = '/search/suggest/mobile';
  static const String searchSongListPage = '/search/song/list/page';
  static const String searchLyric = '/search/lyric';

  // ---------- 播放 ----------
  static const String songUrlV1 = '/song/url/v1';
  static const String scrobble = '/scrobble';
}
