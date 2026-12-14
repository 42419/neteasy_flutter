import 'dart:convert';

import '../../utils/highlight.dart';
import '../../viewmodels/search.dart';
import '../../viewmodels/song.dart';
import 'json_utils.dart';
import 'library_mapper.dart';

/// `/search/default` → 搜索框默认词。
///
/// 提示文案用 `styleKeyword` 拼成「歌名 歌手」，
/// 没有就退回 `showKeyword`；真正去搜的词优先 `realkeyword`。
SearchDefault? toSearchDefault(Map<dynamic, dynamic> json) {
  final Map<dynamic, dynamic>? data = asMap(json['data']);
  if (data == null) {
    return null;
  }
  final Map<dynamic, dynamic>? style = asMap(data['styleKeyword']);
  final String keyWord = firstText(<Object?>[style?['keyWord']]);
  final String descWord = firstText(<Object?>[style?['descWord']]);
  final String styled = <String>[
    keyWord,
    descWord,
  ].where((String part) => part.isNotEmpty).join(' ');

  final String hint = firstText(<Object?>[styled, data['showKeyword']]);
  final String keyword = firstText(<Object?>[
    data['realkeyword'],
    keyWord,
    data['showKeyword'],
  ]);
  if (hint.isEmpty && keyword.isEmpty) {
    return null;
  }
  return SearchDefault(
    hint: hint.isNotEmpty ? hint : keyword,
    keyword: keyword.isNotEmpty ? keyword : hint,
  );
}

/// `/search/suggest/mobile` → 联想列表（`data.suggests[]`）。
List<SearchSuggestion> toSuggestions(Map<dynamic, dynamic> json) {
  final Map<dynamic, dynamic>? data = asMap(json['data']);
  return mapList<SearchSuggestion>(data?['suggests'], (
    Map<dynamic, dynamic> raw,
  ) {
    final String keyword = firstText(<Object?>[raw['keyword']]);
    if (keyword.isEmpty) {
      return null;
    }
    return SearchSuggestion(
      keyword: keyword,
      spans: _parseSpans(raw['highLightInfo'], keyword),
      tag: firstText(<Object?>[raw['tag']]),
      skinType: firstText(<Object?>[raw['skinType']]),
      iconUrl: firstText(<Object?>[raw['iconUrl']]),
      tagUrl: firstText(<Object?>[raw['tagUrl']]),
    );
  });
}

/// `highLightInfo` 是个**字符串**，里面才是 JSON：
/// `[{"text":"海海海","highLighted":true},{"text":" 小雪","highLighted":false}]`。
/// 解析不了就把整个词当成一段不高亮的文字，不让一条脏数据拖垮整个列表。
List<HighlightSpan> _parseSpans(Object? raw, String fallback) {
  if (raw is String && raw.isNotEmpty) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        final List<HighlightSpan> spans = <HighlightSpan>[];
        for (final Object? item in decoded) {
          if (item is Map) {
            final String text = (item['text'] as String?) ?? '';
            if (text.isNotEmpty) {
              spans.add(
                HighlightSpan(text, highlighted: item['highLighted'] == true),
              );
            }
          }
        }
        if (spans.isNotEmpty) {
          return spans;
        }
      }
    } on FormatException {
      // 落到下面的兜底
    }
  }
  return <HighlightSpan>[HighlightSpan(fallback)];
}

/// `/search/song/list/page` → 「单曲」一页。
SearchSongPage toSearchSongPage(Map<dynamic, dynamic> json) {
  final Map<dynamic, dynamic>? data = asMap(json['data']);
  final List<SearchSongHit> hits = mapList<SearchSongHit>(
    data?['resources'],
    _toSongHit,
  );
  final Object? words = data?['hlWords'];
  return SearchSongPage(
    hits: hits,
    totalCount: asInt(data?['totalCount']),
    hasMore: data?['hasMore'] == true,
    highlightWords: words is List
        ? words.whereType<String>().where((String w) => w.isNotEmpty).toList()
        : const <String>[],
  );
}

SearchSongHit? _toSongHit(Map<dynamic, dynamic> raw) {
  final Map<dynamic, dynamic>? base = asMap(raw['baseInfo']);
  final Map<dynamic, dynamic>? simple = asMap(base?['simpleSongData']);
  if (simple == null) {
    return null;
  }
  final Song? song = toSong(simple);
  if (song == null) {
    return null;
  }
  final Map<dynamic, dynamic>? ext = asMap(raw['extInfo']);

  final List<SearchLabel> labels = <SearchLabel>[];
  final Object? tags = ext?['algClickableTags'];
  if (tags is List) {
    for (final Object? tag in tags) {
      if (tag is Map) {
        final String text = firstText(<Object?>[tag['text']]);
        if (text.isNotEmpty) {
          labels.add(
            SearchLabel(text: text, clickable: tag['clickable'] == true),
          );
        }
      }
      if (labels.length >= 2) {
        break;
      }
    }
  }

  final ({String title, String suffix}) title = _splitTitle(simple);
  return SearchSongHit(
    song: song,
    title: title.title,
    titleSuffix: title.suffix,
    artistLine: _artistLine(simple, ext?['artistTns']),
    badges: songBadges(simple),
    labels: labels,
    starCountDesc: firstText(<Object?>[ext?['starCountDesc']]),
    stared: ext?['stared'] == true,
  );
}

/// `/search/lyric` → 「歌词」一页。
SearchLyricPage toSearchLyricPage(Map<dynamic, dynamic> json) {
  final Map<dynamic, dynamic>? data = asMap(json['data']);
  return SearchLyricPage(
    hits: mapList<SearchLyricHit>(data?['resources'], (
      Map<dynamic, dynamic> raw,
    ) {
      final Map<dynamic, dynamic>? simple = asMap(raw['song']);
      if (simple == null) {
        return null;
      }
      final Song? song = toSong(simple);
      if (song == null) {
        return null;
      }
      final ({String title, String suffix}) title = _splitTitle(simple);
      return SearchLyricHit(
        song: song,
        title: title.title,
        titleSuffix: title.suffix,
        artistLine: _artistLine(simple, null),
        badges: songBadges(simple),
        lyric: (raw['lyric'] as String?) ?? '',
        matchedLyric: (raw['matchedLyric'] as String?) ?? '',
        highlightText: (raw['highlightText'] as String?) ?? '',
      );
    }),
    totalCount: asInt(data?['totalCount']),
    // 歌词接口的字段叫 `more`，和单曲接口的 `hasMore` 不一样
    hasMore: data?['more'] == true,
  );
}

/// 歌名拆成「主标题 + 括号后缀」。
///
/// 服务端在 `mainTitle` / `additionalTitle` 里已经拆好了，括号全角还是半角、
/// 中间有没有空格都照原样保留（`海海海 (DJ版)`、`海海海（浴室氛围版）`）；
/// 这两个字段缺了才退回 `alia[0]`，自己补一层半角括号。
({String title, String suffix}) _splitTitle(Map<dynamic, dynamic> simple) {
  // 这两段必须原样取，不能走 `firstText`：它会 trim，而 `海海海 ` 的尾空格
  // 正是主标题与 `(DJ版)` 之间的间隔
  final Object? rawMain = simple['mainTitle'];
  final Object? rawExtra = simple['additionalTitle'];
  final String main = rawMain is String ? rawMain : '';
  final String extra = rawExtra is String ? rawExtra : '';
  if (main.trim().isNotEmpty && extra.trim().isNotEmpty) {
    return (title: main, suffix: extra);
  }
  final String name = firstText(<Object?>[simple['name']]);
  final String alias = _alias(simple);
  return (title: name, suffix: alias.isEmpty ? '' : ' ($alias)');
}

/// 歌名后面括号里的别名（`alia[0]`）。
String _alias(Map<dynamic, dynamic> simple) {
  final Object? alia = simple['alia'];
  if (alia is List) {
    for (final Object? item in alia) {
      if (item is String && item.trim().isNotEmpty) {
        return item.trim();
      }
    }
  }
  return '';
}

/// 「歌手 - 专辑」。单曲接口自带拼好的 `artistTns`，歌词接口没有，自己拼。
String _artistLine(Map<dynamic, dynamic> simple, Object? prepared) {
  final String ready = firstText(<Object?>[prepared]);
  if (ready.isNotEmpty) {
    return ready;
  }
  final Object? artists = simple['ar'];
  final String artist = artists is List
      ? artists
            .whereType<Map>()
            .map((Map a) => (a['name'] as String?) ?? '')
            .where((String name) => name.isNotEmpty)
            .join('/')
      : '';
  final Map<dynamic, dynamic>? album = asMap(simple['al']);
  final String albumName = firstText(<Object?>[album?['name']]);
  return <String>[
    artist,
    albumName,
  ].where((String part) => part.isNotEmpty).join(' - ');
}

/// 结果行歌名下面的角标，顺序固定为：原唱、VIP、音质。
///
/// 三个来源都在歌曲对象本身上，单曲和歌词两个结果共用：
/// - 原唱：`originCoverType == 1`
/// - VIP：`fee == 1`（`fee == 8` 是「VIP 才能下载」，不算）
/// - 音质只显示**最高**的一个，取 `privilege.maxBrLevel`：
///   `jymaster` 超清母带 > `sky` 沉浸声 > `hires` Hi-Res > `lossless` SQ，其余不显示
List<String> songBadges(Map<dynamic, dynamic> simple) {
  final List<String> badges = <String>[];
  if (asInt(simple['originCoverType']) == 1) {
    badges.add('原唱');
  }
  if (asInt(simple['fee']) == 1) {
    badges.add('VIP');
  }
  final Map<dynamic, dynamic>? privilege = asMap(simple['privilege']);
  final String quality = switch (privilege?['maxBrLevel']) {
    'jymaster' => '超清母带',
    'sky' => '沉浸声',
    'hires' => 'Hi-Res',
    'lossless' => 'SQ',
    _ => '',
  };
  if (quality.isNotEmpty) {
    badges.add(quality);
  }
  return badges;
}
