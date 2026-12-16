import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/rank.dart';
import '../viewmodels/search.dart';
import '../viewmodels/song.dart';

/// 搜索首页的进程内缓存：默认词、榜单列表、每个榜单卡的前 N 首歌。
///
/// 搜索页每次进入都会新建 `SearchStore`，但榜单数据不该跟着重拉：
/// 冷启动后第一次进入时取一次，之后退出再进都直接读这里。
/// 只存内存，不落盘——每次冷启动重新取。
class SearchHomeCache {
  SearchHomeCache(this._repo);

  final NcmRepository _repo;

  /// 榜单卡一次最多放几张
  static const int rankCardLimit = 10;

  /// 榜单卡每张放几首
  static const int rankSongLimit = 20;

  SearchDefault? _defaultWord;
  List<Rank>? _ranks;
  final Map<int, List<Song>> _rankSongs = <int, List<Song>>{};

  Future<Result<SearchDefault>>? _defaultRequest;
  Future<Result<List<Rank>>>? _ranksRequest;
  final Map<int, Future<Result<List<Song>>>> _rankSongRequests =
      <int, Future<Result<List<Song>>>>{};

  /// 已经取到的默认词；没取过或上次失败时为 null
  SearchDefault? get defaultWord => _defaultWord;

  /// 已经取到的榜单；没取过或上次失败时为 null
  List<Rank>? get ranks => _ranks;

  /// 某个榜已经取到的歌；没取过或上次失败时为 null
  List<Song>? rankSongs(int rankId) => _rankSongs[rankId];

  /// 取默认词。成功一次后一直用内存里的；失败不缓存，下次进入可以重试。
  Future<Result<SearchDefault>> loadDefault() {
    final SearchDefault? cached = _defaultWord;
    if (cached != null) {
      return Future<Result<SearchDefault>>.value(Ok<SearchDefault>(cached));
    }
    final Future<Result<SearchDefault>>? pending = _defaultRequest;
    if (pending != null) {
      return pending;
    }
    // 返回带清理的 Future 本身；若丢弃 whenComplete 的派生 Future，
    // 原请求抛异常时会在调用方之外再多出一个未处理异常。
    late final Future<Result<SearchDefault>> request;
    request = _fetchDefault().whenComplete(() {
      if (identical(_defaultRequest, request)) {
        _defaultRequest = null;
      }
    });
    _defaultRequest = request;
    return request;
  }

  Future<Result<SearchDefault>> _fetchDefault() async {
    final Result<SearchDefault> result = await _repo.searchDefault();
    if (result is Ok<SearchDefault>) {
      _defaultWord = result.value;
    }
    return result;
  }

  /// 取榜单列表。和 [loadDefault] 一样，成功后常驻、失败下次可重试。
  Future<Result<List<Rank>>> loadRanks() {
    final List<Rank>? cached = _ranks;
    if (cached != null) {
      return Future<Result<List<Rank>>>.value(Ok<List<Rank>>(cached));
    }
    final Future<Result<List<Rank>>>? pending = _ranksRequest;
    if (pending != null) {
      return pending;
    }
    late final Future<Result<List<Rank>>> request;
    request = _fetchRanks().whenComplete(() {
      if (identical(_ranksRequest, request)) {
        _ranksRequest = null;
      }
    });
    _ranksRequest = request;
    return request;
  }

  Future<Result<List<Rank>>> _fetchRanks() async {
    final Result<List<Rank>> result = await _repo.toplists(
      limit: rankCardLimit,
    );
    if (result is Ok<List<Rank>>) {
      _ranks = result.value;
    }
    return result;
  }

  /// 取某个榜单的歌。同一张卡被两处同时触发时共用这次请求；
  /// 失败不缓存，退出搜索页再进可以重试。
  Future<Result<List<Song>>> loadRankSongs(int rankId) {
    final List<Song>? cached = _rankSongs[rankId];
    if (cached != null) {
      return Future<Result<List<Song>>>.value(Ok<List<Song>>(cached));
    }
    final Future<Result<List<Song>>>? pending = _rankSongRequests[rankId];
    if (pending != null) {
      return pending;
    }
    late final Future<Result<List<Song>>> request;
    request = _fetchRankSongs(rankId).whenComplete(() {
      if (identical(_rankSongRequests[rankId], request)) {
        _rankSongRequests.remove(rankId);
      }
    });
    _rankSongRequests[rankId] = request;
    return request;
  }

  Future<Result<List<Song>>> _fetchRankSongs(int rankId) async {
    final Result<List<Song>> result = await _repo.playlistSongs(
      rankId,
      limit: rankSongLimit,
    );
    if (result is Ok<List<Song>>) {
      _rankSongs[rankId] = result.value;
    }
    return result;
  }
}
