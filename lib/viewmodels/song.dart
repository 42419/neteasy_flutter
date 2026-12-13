/// 歌曲。
///
/// 网易云的歌曲 JSON 有两种形态：搜索/详情把专辑放在 `al`、歌手放在 `ar`，
/// 另一些接口直接平铺 `picUrl`/`artists`，取值时都兜住。
class Song {
  const Song({
    required this.id,
    required this.name,
    required this.artist,
    this.coverUrl = '',
    this.albumName = '',
    this.durationMs = 0,
    this.reason = '',
    this.isVip = false,
    this.mvId = 0,
    this.qualityLevel = '',
  });

  final int id;
  final String name;
  final String artist;
  final String coverUrl;
  final String albumName;
  final int durationMs;

  /// 每日推荐给的推荐语，如「百万红心」「超43%人收藏」；空表示没有
  final String reason;

  /// 需要会员才能完整播放（`fee == 1`）
  final bool isVip;

  /// 关联 MV 的 id；0 表示没有 MV。列表行据此决定画不画 MV 徽章
  final int mvId;

  /// 曲库最高音质档位（`privilege.maxBrLevel`）：`jymaster` / `sky` /
  /// `hires` / `lossless`。空串表示接口没给这一项
  final String qualityLevel;

  /// 音质角标文案；没有音质信息返回空串。歌单详情、搜索结果共用同一套口径
  String get qualityLabel {
    return switch (qualityLevel) {
      'jymaster' => '超清母带',
      'sky' => '沉浸声',
      'hires' => 'Hi-Res',
      'lossless' => 'SQ',
      _ => '',
    };
  }

  /// 列表里副标题：歌手 · 专辑，空的部分自动省略。
  String get subtitle {
    if (artist.isEmpty) {
      return albumName;
    }
    if (albumName.isEmpty) {
      return artist;
    }
    return '$artist · $albumName';
  }
}
