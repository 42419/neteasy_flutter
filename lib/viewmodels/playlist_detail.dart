import '../utils/format.dart';
import 'song.dart';

/// 歌单详情（`/playlist/detail`）的头部字段 + 已取到的歌曲。
///
/// 列表是分页拉的，所以 [songs] 可能少于 [trackCount]；[songIds] 来自
/// `trackIds`（完整不截断），「播放全部」要补全歌曲时用它核对数量。
/// 只放数据与派生 getter，JSON 解析在 `api/mapper/playlist_detail_mapper.dart`。
class PlaylistDetail {
  const PlaylistDetail({
    required this.id,
    required this.name,
    required this.coverUrl,
    required this.specialType,
    required this.creatorId,
    required this.creatorName,
    required this.creatorAvatarUrl,
    required this.description,
    required this.playCount,
    required this.trackCount,
    required this.cloudTrackCount,
    required this.shareCount,
    required this.commentCount,
    required this.subscribedCount,
    required this.subscribed,
    required this.tags,
    required this.songs,
    required this.songIds,
  });

  final int id;
  final String name;
  final String coverUrl;

  /// 5 = 我喜欢的音乐，0 = 普通歌单，10 = 榜单
  final int specialType;

  final int creatorId;
  final String creatorName;
  final String creatorAvatarUrl;

  /// 简介；我喜欢的音乐为空串
  final String description;

  final int playCount;
  final int trackCount;

  /// 云盘里的歌单独计数：官方「我喜欢的音乐」显示 124首 = 121 + 3
  final int cloudTrackCount;
  final int shareCount;
  final int commentCount;
  final int subscribedCount;
  final bool subscribed;

  /// 歌单标签（普通歌单作者行后面接第一个；我喜欢的音乐为空）
  final List<String> tags;

  final List<Song> songs;

  /// `playlist.trackIds[].id`，与 [trackCount] 同长
  final List<int> songIds;

  bool get isLikedMusic => specialType == 5;

  /// 头部标题：我喜欢的音乐固定显示，不用接口里的「{昵称}喜欢的音乐」
  String get displayTitle => isLikedMusic ? '我喜欢的音乐' : name;

  /// 头部封面：我喜欢的音乐用第一首喜欢歌曲的专辑图（官方「心动封面」），
  /// 其余用歌单封面
  String get headerCoverUrl {
    if (isLikedMusic && songs.isNotEmpty && songs.first.coverUrl.isNotEmpty) {
      return songs.first.coverUrl;
    }
    return coverUrl;
  }

  /// 已取到的歌曲总时长（毫秒）。>1000 首时 `tracks` 被上游截断，
  /// 这里只是下限——超过 5 小时照样显示「大于5小时」
  int get knownDurationMs =>
      songs.fold(0, (int sum, Song song) => sum + song.durationMs);

  /// 「211首 · 大于5小时」；歌曲还没到齐时只显示首数
  String get countLine {
    final String duration = formatPlaylistDuration(knownDurationMs);
    final int total = trackCount + cloudTrackCount;
    return duration.isEmpty ? '$total首' : '$total首 · $duration';
  }
}
