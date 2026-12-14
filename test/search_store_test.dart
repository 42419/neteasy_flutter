import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/search_store.dart';
import 'package:neteasy_flutter/utils/highlight.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/rank.dart';
import 'package:neteasy_flutter/viewmodels/search.dart';
import 'package:neteasy_flutter/viewmodels/song.dart';

SearchSongHit songHit(int id, {bool stared = false}) => SearchSongHit(
  song: Song(id: id, name: '歌$id', artist: '歌手'),
  title: '歌$id',
  titleSuffix: '',
  artistLine: '歌手 - 专辑',
  badges: const <String>[],
  labels: const <SearchLabel>[],
  starCountDesc: '',
  stared: stared,
);

SearchLyricHit lyricHit(int id) => SearchLyricHit(
  song: Song(id: id, name: '歌$id', artist: '歌手'),
  title: '歌$id',
  titleSuffix: '',
  artistLine: '歌手 - 专辑',
  badges: const <String>[],
  lyric: '第一行\n第二行',
  matchedLyric: '第一行',
  highlightText: '第',
);

/// 只实现搜索页用到的几个方法，其余调用会直接抛错，免得悄悄走偏。
class FakeRepo extends Fake implements NcmRepository {
  final List<String> suggestCalls = <String>[];
  final List<({String keyword, int offset})> songCalls =
      <({String keyword, int offset})>[];
  final List<({String keyword, int offset})> lyricCalls =
      <({String keyword, int offset})>[];
  final List<int> rankSongCalls = <int>[];
  int defaultCalls = 0;
  int toplistCalls = 0;

  Future<Result<SearchDefault>> Function() onDefault = () async =>
      const Ok<SearchDefault>(SearchDefault(hint: '提示 歌手', keyword: '提示'));
  Future<Result<List<Rank>>> Function() onToplists = () async =>
      Ok<List<Rank>>(<Rank>[Rank(id: 1, name: '热歌榜', coverUrl: '')]);
  Future<Result<List<SearchSuggestion>>> Function(String keyword) onSuggest =
      (String keyword) async => Ok<List<SearchSuggestion>>(<SearchSuggestion>[
        SearchSuggestion(
          keyword: '$keyword联想',
          spans: <HighlightSpan>[HighlightSpan(keyword, highlighted: true)],
        ),
      ]);
  Future<Result<SearchSongPage>> Function(String keyword, int offset) onSongs =
      (String keyword, int offset) async => Ok<SearchSongPage>(
        SearchSongPage(
          hits: <SearchSongHit>[
            for (int i = offset; i < offset + 20; i++) songHit(i + 1),
          ],
          totalCount: 45,
          hasMore: offset + 20 < 45,
          highlightWords: <String>[keyword],
        ),
      );
  Future<Result<SearchLyricPage>> Function(String keyword, int offset)
  onLyrics = (String keyword, int offset) async => Ok<SearchLyricPage>(
    SearchLyricPage(
      hits: <SearchLyricHit>[
        for (int i = offset; i < offset + 20; i++) lyricHit(i + 1),
      ],
      totalCount: 60,
      // 真实接口的 more 一直是 false
      hasMore: false,
    ),
  );
  Future<Result<List<Song>>> Function(int id) onRankSongs = (int id) async =>
      Ok<List<Song>>(<Song>[Song(id: id * 100, name: '榜单歌', artist: '歌手')]);

  @override
  Future<Result<SearchDefault>> searchDefault() {
    defaultCalls++;
    return onDefault();
  }

  @override
  Future<Result<List<Rank>>> toplists({int limit = 10}) {
    toplistCalls++;
    return onToplists();
  }

  @override
  Future<Result<List<SearchSuggestion>>> searchSuggest(String keyword) {
    suggestCalls.add(keyword);
    return onSuggest(keyword);
  }

  @override
  Future<Result<SearchSongPage>> searchSongs(
    String keyword, {
    int offset = 0,
    int limit = 30,
  }) {
    songCalls.add((keyword: keyword, offset: offset));
    return onSongs(keyword, offset);
  }

  @override
  Future<Result<SearchLyricPage>> searchLyrics(
    String keyword, {
    int offset = 0,
    int limit = 30,
  }) {
    lyricCalls.add((keyword: keyword, offset: offset));
    return onLyrics(keyword, offset);
  }

  @override
  Future<Result<List<Song>>> playlistSongs(int id, {int limit = 20}) {
    rankSongCalls.add(id);
    return onRankSongs(id);
  }
}

/// 让出事件循环，等已经排队的异步结果都落地
Future<void> settle([int ms = 0]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  late FakeRepo repo;
  late SearchStore store;

  setUp(() {
    repo = FakeRepo();
    store = SearchStore(repo, suggestDelay: const Duration(milliseconds: 20));
  });

  tearDown(() => store.dispose());

  group('首页', () {
    test('取到默认词和榜单；都成功后不再重复请求', () async {
      await store.loadHome();
      expect(store.defaultWord!.hint, '提示 歌手');
      expect(store.ranks.single.name, '热歌榜');
      await store.loadHome();
      expect(repo.defaultCalls, 1);
      expect(repo.toplistCalls, 1);
    });

    test('有一个失败：另一个照常显示，下次进来再试', () async {
      repo.onDefault = () async => const Err<SearchDefault>(AppError('断网'));
      await store.loadHome();
      expect(store.defaultWord, isNull);
      expect(store.ranks, isNotEmpty);

      repo.onDefault = () async =>
          const Ok<SearchDefault>(SearchDefault(hint: 'x', keyword: 'x'));
      await store.loadHome();
      expect(store.defaultWord, isNotNull);
      expect(repo.defaultCalls, 2);
    });

    test('榜单卡的歌只取一次，失败也不会反复重试', () async {
      await store.ensureRankSongs(7);
      await store.ensureRankSongs(7);
      expect(repo.rankSongCalls, <int>[7]);
      expect(store.rankSongs(7)!.single.id, 700);

      repo.onRankSongs = (int id) async =>
          const Err<List<Song>>(AppError('断网'));
      await store.ensureRankSongs(8);
      await store.ensureRankSongs(8);
      expect(repo.rankSongCalls, <int>[7, 8]);
      expect(store.rankSongs(8), isNull);
    });
  });

  group('联想', () {
    test('连续输入只在停下后请求一次，用最后的文字', () async {
      store.onInput('海');
      store.onInput('海海');
      store.onInput('海海海');
      await settle(80);
      expect(repo.suggestCalls, <String>['海海海']);
      expect(store.suggestions.single.keyword, '海海海联想');
    });

    test('清空输入：联想清掉，也不再请求', () async {
      store.onInput('海');
      await settle(80);
      expect(store.suggestions, isNotEmpty);
      store.onInput('   ');
      expect(store.suggestions, isEmpty);
      await settle(80);
      expect(repo.suggestCalls.length, 1);
    });

    test('先发的请求后回来：过期了，不覆盖新结果', () async {
      final Completer<Result<List<SearchSuggestion>>> slow =
          Completer<Result<List<SearchSuggestion>>>();
      repo.onSuggest = (String keyword) {
        if (keyword == '慢') {
          return slow.future;
        }
        return Future<Result<List<SearchSuggestion>>>.value(
          Ok<List<SearchSuggestion>>(<SearchSuggestion>[
            SearchSuggestion(keyword: '快的', spans: const <HighlightSpan>[]),
          ]),
        );
      };
      store.onInput('慢');
      await settle(60);
      store.onInput('快');
      await settle(60);
      expect(store.suggestions.single.keyword, '快的');

      slow.complete(
        Ok<List<SearchSuggestion>>(<SearchSuggestion>[
          SearchSuggestion(keyword: '慢的', spans: const <HighlightSpan>[]),
        ]),
      );
      await settle();
      expect(store.suggestions.single.keyword, '快的');
    });

    test('联想失败：列表置空，不抛错', () async {
      repo.onSuggest = (String keyword) async =>
          const Err<List<SearchSuggestion>>(AppError('断网'));
      store.onInput('海');
      await settle(80);
      expect(store.suggestions, isEmpty);
    });

    test('提交搜索会清掉联想，在途的联想也作废', () async {
      store.onInput('海');
      await settle(80);
      expect(store.suggestions, isNotEmpty);
      store.submit('海海海');
      expect(store.suggestions, isEmpty);
    });
  });

  group('单曲结果', () {
    test('提交后取第一页，记下关键词与高亮词', () async {
      store.submit('  海海海 ');
      await settle();
      expect(store.keyword, '海海海');
      expect(repo.songCalls.single, (keyword: '海海海', offset: 0));
      expect(store.songs.items.length, 20);
      expect(store.songs.totalCount, 45);
      expect(store.songs.hasMore, isTrue);
      expect(store.highlightWords, <String>['海海海']);
    });

    test('空关键词不搜', () async {
      store.submit('   ');
      await settle();
      expect(store.keyword, isNull);
      expect(repo.songCalls, isEmpty);
    });

    test('翻页：offset 是已经取到的条数，结果追加在后面', () async {
      store.submit('海海海');
      await settle();
      store.loadMore();
      await settle();
      expect(repo.songCalls.map((c) => c.offset), <int>[0, 20]);
      expect(store.songs.items.length, 40);
      store.loadMore();
      await settle();
      expect(repo.songCalls.map((c) => c.offset), <int>[0, 20, 40]);
      expect(store.songs.items.length, 60);
    });

    test('翻页时重复的歌按 id 去掉，没有新东西就不再翻', () async {
      repo.onSongs = (String keyword, int offset) async => Ok<SearchSongPage>(
        SearchSongPage(
          hits: <SearchSongHit>[for (int i = 1; i <= 20; i++) songHit(i)],
          totalCount: 100,
          hasMore: true,
          highlightWords: const <String>[],
        ),
      );
      store.submit('海');
      await settle();
      store.loadMore(); // 返回的还是同样 20 首
      await settle();
      expect(store.songs.items.length, 20);
      expect(store.songs.hasMore, isFalse);
    });

    test('取够总数后 hasMore 为 false', () async {
      store.submit('海');
      await settle();
      store.loadMore();
      await settle();
      store.loadMore();
      await settle();
      expect(store.songs.hasMore, isFalse);
    });

    test('正在请求时再触发翻页会被忽略', () async {
      final Completer<Result<SearchSongPage>> pending =
          Completer<Result<SearchSongPage>>();
      repo.onSongs = (String keyword, int offset) => pending.future;
      store.submit('海');
      await settle();
      store.loadMore();
      store.loadMore();
      await settle();
      expect(repo.songCalls.length, 1);
    });

    test('失败：记下错误；重试成功后清掉', () async {
      repo.onSongs = (String keyword, int offset) async =>
          const Err<SearchSongPage>(AppError('网络不通'));
      store.submit('海');
      await settle();
      expect(store.songs.error, '网络不通');
      expect(store.songs.items, isEmpty);

      repo.onSongs = (String keyword, int offset) async => Ok<SearchSongPage>(
        SearchSongPage(
          hits: <SearchSongHit>[songHit(1)],
          totalCount: 1,
          hasMore: false,
          highlightWords: const <String>[],
        ),
      );
      store.retry();
      await settle();
      expect(store.songs.error, isNull);
      expect(store.songs.items.length, 1);
    });

    test('换了关键词：旧请求后回来不能覆盖新结果', () async {
      final Completer<Result<SearchSongPage>> slow =
          Completer<Result<SearchSongPage>>();
      repo.onSongs = (String keyword, int offset) {
        if (keyword == '旧') {
          return slow.future;
        }
        return Future<Result<SearchSongPage>>.value(
          Ok<SearchSongPage>(
            SearchSongPage(
              hits: <SearchSongHit>[songHit(99)],
              totalCount: 1,
              hasMore: false,
              highlightWords: const <String>[],
            ),
          ),
        );
      };
      store.submit('旧');
      await settle();
      store.submit('新');
      await settle();
      slow.complete(
        Ok<SearchSongPage>(
          SearchSongPage(
            hits: <SearchSongHit>[songHit(1), songHit(2)],
            totalCount: 2,
            hasMore: false,
            highlightWords: const <String>[],
          ),
        ),
      );
      await settle();
      expect(store.keyword, '新');
      expect(store.songs.items.map((h) => h.song.id), <int>[99]);
    });

    test('回到首页后，在途的结果回来也不再显示', () async {
      final Completer<Result<SearchSongPage>> slow =
          Completer<Result<SearchSongPage>>();
      repo.onSongs = (String keyword, int offset) => slow.future;
      store.submit('海');
      await settle();
      store.clearResults();
      slow.complete(
        Ok<SearchSongPage>(
          SearchSongPage(
            hits: <SearchSongHit>[songHit(1)],
            totalCount: 1,
            hasMore: false,
            highlightWords: const <String>[],
          ),
        ),
      );
      await settle();
      expect(store.keyword, isNull);
      expect(store.songs.items, isEmpty);
    });
  });

  group('歌词结果', () {
    test('切到歌词标签才去取第一页，切回来不重复取', () async {
      store.submit('海海海');
      await settle();
      expect(repo.lyricCalls, isEmpty);

      store.selectTab(SearchTab.lyrics);
      await settle();
      expect(repo.lyricCalls.single, (keyword: '海海海', offset: 0));
      expect(store.lyrics.items.length, 20);

      store.selectTab(SearchTab.songs);
      store.selectTab(SearchTab.lyrics);
      await settle();
      expect(repo.lyricCalls.length, 1);
    });

    test('服务端 more 一直是 false 但总数没取够：继续翻，直到没有新东西', () async {
      store.submit('海海海');
      store.selectTab(SearchTab.lyrics);
      await settle();
      expect(store.lyrics.hasMore, isTrue); // 20 < 总数 60

      store.loadMore();
      await settle();
      store.loadMore();
      await settle();
      expect(store.lyrics.items.length, 60);
      expect(store.lyrics.hasMore, isFalse);
    });

    test('展开 / 收起歌词，换了关键词就全部收起', () async {
      store.toggleLyric(5);
      expect(store.isLyricExpanded(5), isTrue);
      store.toggleLyric(5);
      expect(store.isLyricExpanded(5), isFalse);

      store.toggleLyric(6);
      store.submit('新词');
      expect(store.isLyricExpanded(6), isFalse);
    });
  });

  group('歌词页的红心', () {
    Future<Result<SearchSongPage>> songsPage(
      String keyword,
      int offset, {
      required List<SearchSongHit> hits,
    }) async => Ok<SearchSongPage>(
      SearchSongPage(
        hits: hits,
        totalCount: hits.length,
        hasMore: false,
        highlightWords: <String>[keyword],
      ),
    );

    test('复用单曲结果的收藏状态，不再额外请求', () async {
      repo.onSongs = (String keyword, int offset) => songsPage(
        keyword,
        offset,
        hits: <SearchSongHit>[songHit(1, stared: true), songHit(2)],
      );
      store.submit('海');
      await settle(10);

      expect(store.isStared(1), isTrue);
      expect(store.isStared(2), isFalse);
      expect(store.isStared(99), isFalse);
      // 只发了单曲那一次，没有为红心单独请求歌词
      expect(repo.songCalls.length, 1);
      expect(repo.lyricCalls, isEmpty);
    });

    test('换关键词后清空，不会把上一次的收藏态带过去', () async {
      repo.onSongs = (String keyword, int offset) => songsPage(
        keyword,
        offset,
        hits: <SearchSongHit>[songHit(1, stared: true)],
      );
      store.submit('旧');
      await settle(10);
      expect(store.isStared(1), isTrue);

      repo.onSongs = (String keyword, int offset) =>
          songsPage(keyword, offset, hits: <SearchSongHit>[songHit(9)]);
      store.submit('新');
      await settle(10);
      expect(store.isStared(1), isFalse);
      // 每次搜索都从单曲开始
      expect(store.tab, SearchTab.songs);
    });
  });
}
