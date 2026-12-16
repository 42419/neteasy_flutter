import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/rank.dart';
import '../viewmodels/search.dart';
import '../viewmodels/song.dart';
import 'search_home_cache.dart';

/// 搜索结果的两个标签页。另外还有歌单、播客、专辑等十几个，这里只做这两个。
enum SearchTab { songs, lyrics }

/// 一个标签页的结果状态（分页）。
class SearchResultState<T> {
  const SearchResultState({
    this.items = const [],
    this.totalCount = 0,
    this.hasMore = false,
    this.loading = false,
    this.started = false,
    this.error,
  });

  final List<T> items;
  final int totalCount;

  /// 还能不能再往下翻一页
  final bool hasMore;

  /// 正在请求（首页或下一页）
  final bool loading;

  /// 是否已经发起过第一次请求；没发起过的标签页切过去时才去取
  final bool started;

  /// 最近一次请求的错误文案；成功后清空
  final String? error;

  SearchResultState<T> copyWith({
    List<T>? items,
    int? totalCount,
    bool? hasMore,
    bool? loading,
    bool? started,
    String? error,
    bool clearError = false,
  }) {
    return SearchResultState<T>(
      items: items ?? this.items,
      totalCount: totalCount ?? this.totalCount,
      hasMore: hasMore ?? this.hasMore,
      loading: loading ?? this.loading,
      started: started ?? this.started,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// 搜索页的状态：首页（默认词、榜单卡）、输入时的联想、结果（单曲 / 歌词）。
///
/// 搜索历史单独放在 `SearchHistoryStore`（要落本地）。
class SearchStore extends ChangeNotifier {
  SearchStore(
    this._repo, {
    this.suggestDelay = const Duration(milliseconds: 250),
    SearchHomeCache? homeCache,
  }) : _homeCache = homeCache ?? SearchHomeCache(_repo) {
    _defaultWord = _homeCache.defaultWord;
    _ranks = _homeCache.ranks ?? const <Rank>[];
    _homeLoaded = _defaultWord != null && _homeCache.ranks != null;
  }

  final NcmRepository _repo;

  /// 搜索首页的跨页面缓存；App 里由根 Provider 让每个 SearchStore 共用同一份
  final SearchHomeCache _homeCache;

  /// 停止输入多久后才去取联想，免得每敲一个字发一次请求
  final Duration suggestDelay;

  bool _disposed = false;

  // ---------- 首页 ----------

  SearchDefault? _defaultWord;
  List<Rank> _ranks = const <Rank>[];
  bool _homeLoaded = false;
  final Map<int, List<Song>> _rankSongs = <int, List<Song>>{};
  final Set<int> _rankLoading = <int>{};
  final Set<int> _rankFailed = <int>{};

  /// 搜索框的默认词；还没取到或取失败为 null
  SearchDefault? get defaultWord => _defaultWord;

  /// 首页底部横滑的榜单卡
  List<Rank> get ranks => _ranks;

  /// 某个榜取到的歌；还没取到为 null
  List<Song>? rankSongs(int rankId) => _rankSongs[rankId];

  /// 榜单卡一次最多放几张
  static const int rankCardLimit = SearchHomeCache.rankCardLimit;

  /// 榜单卡每张放几首
  static const int rankSongLimit = SearchHomeCache.rankSongLimit;

  /// 取默认词和榜单列表。同一进程里第一次进入搜索页时才发请求，
  /// 之后直接用 [SearchHomeCache] 里的结果；失败了下次进入还会再试。
  Future<void> loadHome() async {
    if (_homeLoaded) {
      return;
    }
    // 别的 SearchStore 可能刚把缓存填好，先把能显示的内容同步拿过来
    _defaultWord ??= _homeCache.defaultWord;
    _ranks = _homeCache.ranks ?? _ranks;
    final Future<Result<SearchDefault>> defaultFuture = _homeCache
        .loadDefault();
    final Future<Result<List<Rank>>> ranksFuture = _homeCache.loadRanks();
    final Result<SearchDefault> defaultResult = await defaultFuture;
    final Result<List<Rank>> ranksResult = await ranksFuture;
    if (defaultResult is Ok<SearchDefault>) {
      _defaultWord = defaultResult.value;
    }
    if (ranksResult is Ok<List<Rank>>) {
      _ranks = ranksResult.value;
    }
    _homeLoaded = _homeCache.defaultWord != null && _homeCache.ranks != null;
    _notify();
  }

  /// 榜单卡出现在屏幕上时才取它的歌，别一进页面就发十几个请求。
  Future<void> ensureRankSongs(int rankId) async {
    if (_rankSongs.containsKey(rankId) ||
        _rankLoading.contains(rankId) ||
        _rankFailed.contains(rankId)) {
      return;
    }
    final List<Song>? cached = _homeCache.rankSongs(rankId);
    if (cached != null) {
      // 在 initState 里调用，先不要 notify；紧接着的 build 会读到
      _rankSongs[rankId] = cached;
      return;
    }
    _rankLoading.add(rankId);
    final Result<List<Song>> result = await _homeCache.loadRankSongs(rankId);
    _rankLoading.remove(rankId);
    switch (result) {
      case Ok(:final List<Song> value):
        _rankSongs[rankId] = value;
      case Err():
        // 记下失败，不然界面一重建又来请求，失败就会死循环
        _rankFailed.add(rankId);
    }
    _notify();
  }

  // ---------- 联想 ----------

  List<SearchSuggestion> _suggestions = const <SearchSuggestion>[];
  Timer? _suggestTimer;
  int _suggestToken = 0;

  List<SearchSuggestion> get suggestions => _suggestions;

  /// 输入框的文字变了：防抖后取联想；清空了就把联想也清掉。
  void onInput(String text) {
    _suggestTimer?.cancel();
    final int token = ++_suggestToken;
    final String query = text.trim();
    if (query.isEmpty) {
      if (_suggestions.isNotEmpty) {
        _suggestions = const <SearchSuggestion>[];
        _notify();
      }
      return;
    }
    _suggestTimer = Timer(suggestDelay, () => _fetchSuggest(query, token));
  }

  Future<void> _fetchSuggest(String query, int token) async {
    final Result<List<SearchSuggestion>> result = await _repo.searchSuggest(
      query,
    );
    // 期间又敲了字、或已经提交搜索了：这次的结果过期了
    if (token != _suggestToken) {
      return;
    }
    _suggestions = result is Ok<List<SearchSuggestion>>
        ? result.value
        : const <SearchSuggestion>[];
    _notify();
  }

  void _stopSuggest() {
    _suggestTimer?.cancel();
    _suggestToken++;
    _suggestions = const <SearchSuggestion>[];
  }

  // ---------- 结果 ----------

  String? _keyword;
  SearchTab _tab = SearchTab.songs;
  SearchResultState<SearchSongHit> _songs =
      const SearchResultState<SearchSongHit>();
  SearchResultState<SearchLyricHit> _lyrics =
      const SearchResultState<SearchLyricHit>();
  List<String> _highlightWords = const <String>[];
  final Set<int> _expandedLyrics = <int>{};

  /// 单曲结果带回来的收藏状态，按歌曲 id 索引。
  ///
  /// 歌词接口不下发 `stared`（只有 song/lyric/matchedLyric/highlightText），
  /// 同一个关键词下大部分歌在单曲页里已经有了，直接查这份表补红心，
  /// 不为它再发一次请求。没在单曲结果里出现过的歌就是 false。
  final Map<int, bool> _stared = <int, bool>{};

  bool isStared(int songId) => _stared[songId] ?? false;

  /// 递增即可让旧请求的结果作废（换了关键词、返回首页）
  int _resultToken = 0;

  /// 当前展示结果的关键词；null 表示没有在看结果
  String? get keyword => _keyword;

  SearchTab get tab => _tab;

  SearchResultState<SearchSongHit> get songs => _songs;

  SearchResultState<SearchLyricHit> get lyrics => _lyrics;

  /// 单曲结果里要标红的词（服务端分词），取到之前先用关键词本身
  List<String> get highlightWords => _highlightWords.isNotEmpty
      ? _highlightWords
      : (_keyword == null ? const <String>[] : <String>[_keyword!]);

  bool isLyricExpanded(int songId) => _expandedLyrics.contains(songId);

  void toggleLyric(int songId) {
    if (!_expandedLyrics.remove(songId)) {
      _expandedLyrics.add(songId);
    }
    _notify();
  }

  /// 提交一次搜索：丢掉旧结果，取当前标签页的第一页。
  void submit(String keyword) {
    final String word = keyword.trim();
    if (word.isEmpty) {
      return;
    }
    _stopSuggest();
    _resultToken++;
    _keyword = word;
    // 每次搜索都从「单曲」开始：歌词页的红心要借单曲结果里的收藏状态
    _tab = SearchTab.songs;
    _songs = const SearchResultState<SearchSongHit>();
    _lyrics = const SearchResultState<SearchLyricHit>();
    _highlightWords = const <String>[];
    _expandedLyrics.clear();
    _stared.clear();
    _notify();
    _loadCurrent(more: false);
  }

  /// 回到首页：丢掉结果，在途的请求回来也不再处理。
  void clearResults() {
    _resultToken++;
    _keyword = null;
    _songs = const SearchResultState<SearchSongHit>();
    _lyrics = const SearchResultState<SearchLyricHit>();
    _highlightWords = const <String>[];
    _expandedLyrics.clear();
    _stared.clear();
    _notify();
  }

  /// 切标签页。没取过的标签页这时才去取第一页。
  void selectTab(SearchTab tab) {
    if (_tab == tab) {
      return;
    }
    _tab = tab;
    _notify();
    _loadCurrent(more: false);
  }

  /// 滑到底了：当前标签页再取下一页。
  void loadMore() => _loadCurrent(more: true);

  /// 当前标签页出错后重试。
  void retry() => _loadCurrent(more: true, force: true);

  void _loadCurrent({required bool more, bool force = false}) {
    switch (_tab) {
      case SearchTab.songs:
        unawaited(_loadSongs(more: more, force: force));
      case SearchTab.lyrics:
        unawaited(_loadLyrics(more: more, force: force));
    }
  }

  Future<void> _loadSongs({required bool more, bool force = false}) async {
    final String? query = _keyword;
    if (query == null || _songs.loading) {
      return;
    }
    // 第一页：已经取过就不重复取（切回来的情况）；翻页：没有下一页就不取
    if (!more && _songs.started && !force) {
      return;
    }
    if (more && !_songs.started) {
      return _loadSongs(more: false);
    }
    if (more && !_songs.hasMore && _songs.error == null) {
      return;
    }
    final int token = _resultToken;
    final int offset = more ? _songs.items.length : 0;
    _songs = _songs.copyWith(loading: true, started: true, clearError: true);
    _notify();

    final Result<SearchSongPage> result = await _repo.searchSongs(
      query,
      offset: offset,
    );
    if (token != _resultToken) {
      return;
    }
    switch (result) {
      case Ok(:final SearchSongPage value):
        final List<SearchSongHit> merged = _mergeSongs(
          more ? _songs.items : const <SearchSongHit>[],
          value.hits,
        );
        final bool grew = merged.length > (more ? _songs.items.length : 0);
        if (value.highlightWords.isNotEmpty) {
          _highlightWords = value.highlightWords;
        }
        // 顺手记下收藏状态，歌词页按 id 查
        for (final SearchSongHit hit in value.hits) {
          _stared[hit.song.id] = hit.stared;
        }
        _songs = _songs.copyWith(
          items: merged,
          totalCount: value.totalCount,
          // 这一页有新东西，并且服务端说还有、或者总数还没取够，才继续翻
          hasMore: grew && (value.hasMore || merged.length < value.totalCount),
          loading: false,
        );
      case Err(:final AppError error):
        _songs = _songs.copyWith(loading: false, error: error.message);
    }
    _notify();
  }

  Future<void> _loadLyrics({required bool more, bool force = false}) async {
    final String? query = _keyword;
    if (query == null || _lyrics.loading) {
      return;
    }
    if (!more && _lyrics.started && !force) {
      return;
    }
    if (more && !_lyrics.started) {
      return _loadLyrics(more: false);
    }
    if (more && !_lyrics.hasMore && _lyrics.error == null) {
      return;
    }
    final int token = _resultToken;
    final int offset = more ? _lyrics.items.length : 0;
    _lyrics = _lyrics.copyWith(loading: true, started: true, clearError: true);
    _notify();

    final Result<SearchLyricPage> result = await _repo.searchLyrics(
      query,
      offset: offset,
    );
    if (token != _resultToken) {
      return;
    }
    switch (result) {
      case Ok(:final SearchLyricPage value):
        final List<SearchLyricHit> merged = _mergeLyrics(
          more ? _lyrics.items : const <SearchLyricHit>[],
          value.hits,
        );
        final bool grew = merged.length > (more ? _lyrics.items.length : 0);
        _lyrics = _lyrics.copyWith(
          items: merged,
          totalCount: value.totalCount,
          // 歌词接口的 `more` 不可靠：总数 60 却只给 20 条、`more` 还是 false。
          // 所以只要这页有新东西、总数没取够就继续翻，翻到没有新东西为止
          hasMore: grew && (value.hasMore || merged.length < value.totalCount),
          loading: false,
        );
      case Err(:final AppError error):
        _lyrics = _lyrics.copyWith(loading: false, error: error.message);
    }
    _notify();
  }

  /// 追加时按歌曲 id 去重：服务端翻页偶尔会把上一页末尾的重复给一遍
  List<SearchSongHit> _mergeSongs(
    List<SearchSongHit> existing,
    List<SearchSongHit> incoming,
  ) {
    final Set<int> seen = existing.map((SearchSongHit h) => h.song.id).toSet();
    return <SearchSongHit>[
      ...existing,
      ...incoming.where((SearchSongHit h) => seen.add(h.song.id)),
    ];
  }

  List<SearchLyricHit> _mergeLyrics(
    List<SearchLyricHit> existing,
    List<SearchLyricHit> incoming,
  ) {
    final Set<int> seen = existing.map((SearchLyricHit h) => h.song.id).toSet();
    return <SearchLyricHit>[
      ...existing,
      ...incoming.where((SearchLyricHit h) => seen.add(h.song.id)),
    ];
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _suggestTimer?.cancel();
    super.dispose();
  }
}
