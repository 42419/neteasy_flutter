import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/mapper/playlist_detail_mapper.dart';
import 'package:neteasy_flutter/viewmodels/playlist_detail.dart';
import 'package:neteasy_flutter/viewmodels/song.dart';

void main() {
  group('toPlaylistDetail', () {
    test('字段齐全，且 privileges 与 tracks 按下标并回', () {
      final PlaylistDetail? detail = toPlaylistDetail(_detailJson());

      expect(detail, isNotNull);
      expect(detail!.id, 100);
      expect(detail.name, '测试歌单');
      expect(detail.creatorName, '作者');
      expect(detail.creatorId, 42);
      expect(detail.coverUrl, 'https://p1.music.126.net/cover.jpg');
      expect(detail.description, '', reason: '接口给 null 时统一成空串');
      expect(detail.trackCount, 5);
      expect(detail.cloudTrackCount, 3);
      expect(detail.tags, <String>['流行', '华语'], reason: '去空白、去空串');
      expect(detail.isLikedMusic, isFalse);
      expect(detail.songIds, <int>[1, 2]);

      expect(detail.songs, hasLength(2));
      final Song first = detail.songs.first;
      expect(first.name, '第一首');
      expect(first.isVip, isTrue, reason: 'privilege.fee == 1');
      expect(first.qualityLevel, 'jymaster');
      expect(first.qualityLabel, '超清母带');
      expect(detail.songs[1].qualityLevel, 'hires');
      expect(detail.songs[1].qualityLabel, 'Hi-Res');
    });

    test('我喜欢的音乐：标题固定、头图取第一首、首数把云盘算进去', () {
      final Map<String, dynamic> json = _detailJson();
      final Map<String, dynamic> playlist =
          json['playlist'] as Map<String, dynamic>;
      playlist['name'] = '某某喜欢的音乐';
      playlist['specialType'] = 5;
      playlist['trackCount'] = 118;
      playlist['cloudTrackCount'] = 6;
      final List<dynamic> tracks = playlist['tracks'] as List<dynamic>;
      for (final dynamic track in tracks) {
        (track as Map<String, dynamic>)['dt'] = 3 * 3600 * 1000;
      }

      final PlaylistDetail detail = toPlaylistDetail(json)!;

      expect(detail.isLikedMusic, isTrue);
      expect(detail.displayTitle, '我喜欢的音乐');
      expect(detail.headerCoverUrl, 'https://p1.music.126.net/song1.jpg');
      expect(detail.countLine, '124首 · 大于5小时');
    });

    test('没有 playlist 或没有名字时返回 null', () {
      expect(toPlaylistDetail(<String, dynamic>{}), isNull);
      expect(
        toPlaylistDetail(<String, dynamic>{
          'playlist': <String, dynamic>{'id': 1, 'name': ''},
        }),
        isNull,
      );
    });
  });

  test('toPlaylistSongs 同样按 index 并回 privileges', () {
    final List<Song> songs = toPlaylistSongs(<String, dynamic>{
      'songs': <dynamic>[_song(1, '甲'), _song(2, '乙')],
      'privileges': <dynamic>[
        <String, dynamic>{'id': 1, 'maxBrLevel': 'lossless'},
      ],
    });

    expect(songs, hasLength(2));
    expect(songs[0].qualityLabel, 'SQ');
    expect(songs[1].qualityLabel, '', reason: 'privileges 比歌曲短时缺的按没有音质处理');
  });
}

Map<String, dynamic> _detailJson() {
  return <String, dynamic>{
    'playlist': <String, dynamic>{
      'id': 100,
      'name': '测试歌单',
      'coverImgUrl': 'https://p1.music.126.net/cover.jpg',
      'specialType': 0,
      'creator': <String, dynamic>{
        'userId': 42,
        'nickname': '作者',
        'avatarUrl': 'https://p1.music.126.net/avatar.jpg',
      },
      'description': null,
      'playCount': 1234,
      'trackCount': 5,
      'cloudTrackCount': 3,
      'shareCount': 5,
      'commentCount': 6,
      'subscribedCount': 7,
      'subscribed': false,
      'tags': <dynamic>['流行', ' 华语 ', ''],
      'tracks': <dynamic>[_song(1, '第一首'), _song(2, '第二首')],
      'trackIds': <dynamic>[
        <String, dynamic>{'id': 1},
        <String, dynamic>{'id': 2},
      ],
    },
    'privileges': <dynamic>[
      <String, dynamic>{'id': 1, 'fee': 1, 'maxBrLevel': 'jymaster'},
      <String, dynamic>{'id': 2, 'fee': 0, 'maxBrLevel': 'hires'},
    ],
  };
}

Map<String, dynamic> _song(int id, String name) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'dt': 200000,
    'al': <String, dynamic>{
      'name': '专辑$id',
      'picUrl': 'https://p1.music.126.net/song$id.jpg',
    },
    'ar': <Map<String, dynamic>>[
      <String, dynamic>{'name': '歌手$id'},
    ],
  };
}
