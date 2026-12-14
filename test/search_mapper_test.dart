import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/ncm_mapper.dart';
import 'package:neteasy_flutter/utils/highlight.dart';
import 'package:neteasy_flutter/viewmodels/search.dart';

/// 夹具取自真实接口返回（搜索词「海海海」/「海」），去掉了带账号信息的字段。
Map<String, dynamic> fixture(String name) {
  final String text = File('test/fixtures/search/$name').readAsStringSync();
  return jsonDecode(text) as Map<String, dynamic>;
}

void main() {
  group('搜索默认词', () {
    test('提示文案是「歌名 歌手」，去搜的词用 realkeyword', () {
      final SearchDefault? found = toSearchDefault(fixture('default.json'));
      expect(found, isNotNull);
      expect(found!.hint, '身骑白马 徐佳莹');
      expect(found.keyword, '身骑白马');
    });

    test('没有 styleKeyword 就退回 showKeyword', () {
      final SearchDefault? found = toSearchDefault(<String, dynamic>{
        'data': <String, dynamic>{'showKeyword': '只有一个词', 'realkeyword': ''},
      });
      expect(found!.hint, '只有一个词');
      expect(found.keyword, '只有一个词');
    });

    test('什么都没有返回 null', () {
      expect(
        toSearchDefault(<String, dynamic>{'data': <String, dynamic>{}}),
        isNull,
      );
      expect(toSearchDefault(<String, dynamic>{}), isNull);
    });
  });

  group('联想', () {
    final List<SearchSuggestion> suggestions = toSuggestions(
      fixture('suggest_mobile.json'),
    );

    test('10 条都解析出来', () {
      expect(suggestions.length, 10);
    });

    test('第一条是历史记录：带图标和红心图片标签，没有文字标签', () {
      final SearchSuggestion first = suggestions.first;
      expect(first.keyword, '海海海');
      expect(first.iconUrl, isNotEmpty);
      expect(first.tagUrl, isNotEmpty);
      expect(first.tag, isEmpty);
    });

    test('「听过」标签与红色描边配色', () {
      final SearchSuggestion second = suggestions[1];
      expect(second.keyword, '海海海 小雪');
      expect(second.tag, '听过');
      expect(second.skinType, 'colorPrimary1');
      expect(second.tagUrl, isEmpty);
    });

    test('高亮片段按服务端切好的来：命中的是「海海海」', () {
      final List<HighlightSpan> spans = suggestions[1].spans;
      expect(spans.length, 2);
      expect(spans[0].text, '海海海');
      expect(spans[0].highlighted, isTrue);
      expect(spans[1].text, ' 小雪');
      expect(spans[1].highlighted, isFalse);
    });

    test('highLightInfo 解析失败时，整个词当成一段不高亮的文字', () {
      final List<SearchSuggestion> broken = toSuggestions(<String, dynamic>{
        'data': <String, dynamic>{
          'suggests': <Map<String, dynamic>>[
            <String, dynamic>{'keyword': '海', 'highLightInfo': '不是 JSON'},
            <String, dynamic>{'keyword': '洋'},
          ],
        },
      });
      expect(broken.length, 2);
      expect(broken[0].spans.single.text, '海');
      expect(broken[0].spans.single.highlighted, isFalse);
      expect(broken[1].spans.single.text, '洋');
    });

    test('没有 keyword 的条目被丢掉', () {
      final List<SearchSuggestion> result = toSuggestions(<String, dynamic>{
        'data': <String, dynamic>{
          'suggests': <Map<String, dynamic>>[
            <String, dynamic>{'keyword': ''},
            <String, dynamic>{'keyword': '有效'},
          ],
        },
      });
      expect(result.single.keyword, '有效');
    });
  });

  group('单曲结果', () {
    final SearchSongPage page = toSearchSongPage(
      fixture('song_list_page.json'),
    );

    test('分页信息与高亮词', () {
      expect(page.totalCount, 306);
      expect(page.hasMore, isTrue);
      expect(page.highlightWords, <String>['海海海']);
      expect(page.hits.length, 8);
    });

    test('第一条：别名、歌手 - 专辑、红心与数量、两个小标签', () {
      final SearchSongHit hit = page.hits[0];
      expect(hit.song.name, '海海海');
      // 接口没给 mainTitle/additionalTitle，别名只能自己拼半角括号
      expect(hit.title, '海海海');
      expect(hit.titleSuffix, ' (温柔女声)');
      expect(hit.artistLine, '小雪 - 海海海');
      expect(hit.starCountDesc, '100w+');
      expect(hit.stared, isTrue);
      expect(hit.labels.map((SearchLabel l) => l.text), <String>[
        '最近听过',
        '万人评论',
      ]);
      expect(hit.labels.map((SearchLabel l) => l.clickable), <bool>[
        false,
        true,
      ]);
      // 免费歌、非原唱、最高音质是超清母带
      expect(hit.badges, <String>['超清母带']);
    });

    test('原唱 + VIP + 超清母带，顺序固定', () {
      final SearchSongHit hit = page.hits[1];
      // 这条接口已经把括号拆进 additionalTitle
      expect(hit.titleSuffix, '(DJ版)');
      expect(hit.badges, <String>['原唱', 'VIP', '超清母带']);
      expect(hit.stared, isFalse);
    });

    test('fee == 8（VIP 才能下载）不算 VIP', () {
      expect(page.hits[2].badges, <String>['原唱', '超清母带']);
    });

    test('最高音质是沉浸声时只显示沉浸声', () {
      expect(page.hits[7].badges, <String>['沉浸声']);
      expect(page.hits[7].titleSuffix, ' (才发现我们早就已经回不去从前)');
    });

    test('接口拆好 mainTitle / additionalTitle 时照抄，括号原样保留', () {
      Map<String, dynamic> withTitle({
        required String name,
        required String main,
        required String extra,
      }) {
        final Map<String, dynamic> json = fixture('song_list_page.json');
        final Map<String, dynamic> data = json['data'] as Map<String, dynamic>;
        final List<dynamic> resources = data['resources'] as List<dynamic>;
        final Map<String, dynamic> first = Map<String, dynamic>.from(
          resources[0] as Map<dynamic, dynamic>,
        );
        final Map<String, dynamic> base = Map<String, dynamic>.from(
          first['baseInfo'] as Map<dynamic, dynamic>,
        );
        final Map<String, dynamic> simple = Map<String, dynamic>.from(
          base['simpleSongData'] as Map<dynamic, dynamic>,
        );
        simple['name'] = name;
        simple['mainTitle'] = main;
        simple['additionalTitle'] = extra;
        base['simpleSongData'] = simple;
        first['baseInfo'] = base;
        resources[0] = first;
        return json;
      }

      final SearchSongHit half = toSearchSongPage(
        withTitle(name: '海海海 (DJ版)', main: '海海海 ', extra: '(DJ版)'),
      ).hits[0];
      expect(half.title, '海海海 ');
      expect(half.titleSuffix, '(DJ版)');

      final SearchSongHit full = toSearchSongPage(
        withTitle(name: '海海海（浴室氛围版）', main: '海海海', extra: '（浴室氛围版）'),
      ).hits[0];
      expect(full.title, '海海海');
      expect(full.titleSuffix, '（浴室氛围版）');
    });

    test('没有小标签的结果，labels 为空', () {
      expect(page.hits[3].labels, isEmpty);
    });

    test('可以拿去播放：歌曲 id、歌手、专辑都在', () {
      final SearchSongHit hit = page.hits[0];
      expect(hit.song.id, isNonZero);
      expect(hit.song.artist, '小雪');
      expect(hit.song.albumName, '海海海');
    });
  });

  group('歌词结果', () {
    final SearchLyricPage page = toSearchLyricPage(fixture('lyric.json'));

    test('条数与总数', () {
      expect(page.hits.length, 5);
      expect(page.totalCount, 60);
    });

    test('命中的 3 行、完整歌词、高亮词都在', () {
      final SearchLyricHit hit = page.hits[0];
      expect(hit.song.name, '海海海');
      expect(hit.title, '海海海');
      expect(hit.titleSuffix, ' (温柔女声)');
      expect(hit.highlightText, '海海海');
      expect(hit.matchedLyric.split('\n').length, 3);
      expect(hit.lyric, isNotEmpty);
      expect(hit.lyric.contains('\n'), isTrue);
    });

    test('歌手 - 专辑 由我们自己拼（歌词接口没有现成的）', () {
      expect(page.hits[0].artistLine, '小雪 - 海海海');
      expect(page.hits[2].artistLine, '恻隐 - 全网超燃合集403');
      expect(page.hits[4].artistLine, '王鹤棣/王齐铭WatchMe/朴鲨VPS - 海边探戈');
    });

    test('角标规则和单曲结果一致', () {
      expect(page.hits[0].badges, <String>['超清母带']);
      expect(page.hits[3].badges, <String>['原唱', '超清母带']);
      expect(page.hits[4].badges, <String>['原唱', 'VIP', '超清母带']);
    });
  });

  group('songBadges 的音质取舍', () {
    List<String> badgesFor(String? maxBr, {int fee = 0, int origin = 0}) {
      return songBadges(<String, dynamic>{
        'fee': fee,
        'originCoverType': origin,
        'privilege': <String, dynamic>{'maxBrLevel': maxBr},
      });
    }

    test('音质只显示最高的一个', () {
      expect(badgesFor('jymaster'), <String>['超清母带']);
      expect(badgesFor('sky'), <String>['沉浸声']);
      expect(badgesFor('hires'), <String>['Hi-Res']);
      expect(badgesFor('lossless'), <String>['SQ']);
    });

    test('极高及以下不显示音质', () {
      expect(badgesFor('exhigh'), isEmpty);
      expect(badgesFor('standard'), isEmpty);
      expect(badgesFor(null), isEmpty);
    });

    test('没有 privilege 也不报错', () {
      expect(songBadges(<String, dynamic>{'fee': 1}), <String>['VIP']);
    });
  });
}
