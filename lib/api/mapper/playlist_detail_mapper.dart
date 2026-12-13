import '../../viewmodels/playlist_detail.dart';
import '../../viewmodels/song.dart';
import 'json_utils.dart';
import 'library_mapper.dart';

/// 歌单详情响应 → [PlaylistDetail]。
///
/// 两个关键点（实测）：
/// - `tracks` 与顶层 `privileges` 是**平行数组**，歌曲对象里没有 privilege，
///   必须按下标并回才能判断音质（超清母带）与 VIP；
/// - `tracks` 最多 1000 首（1278 首的歌单只给 1000），`trackIds` 完整。
PlaylistDetail? toPlaylistDetail(Map<dynamic, dynamic> json) {
  final Map<dynamic, dynamic>? playlist = asMap(json['playlist']);
  if (playlist == null) {
    return null;
  }
  final int id = asInt(playlist['id']);
  final String name = (playlist['name'] as String?) ?? '';
  if (id == 0 || name.isEmpty) {
    return null;
  }
  final Map<dynamic, dynamic>? creator = asMap(playlist['creator']);
  return PlaylistDetail(
    id: id,
    name: name,
    coverUrl: (playlist['coverImgUrl'] as String?) ?? '',
    specialType: asInt(playlist['specialType']),
    creatorId: asInt(creator?['userId']),
    creatorName: (creator?['nickname'] as String?) ?? '',
    creatorAvatarUrl: (creator?['avatarUrl'] as String?) ?? '',
    // 我喜欢的音乐这里是 null，统一成空串让界面只判断 isEmpty
    description: (playlist['description'] as String?) ?? '',
    playCount: asInt(playlist['playCount']),
    trackCount: asInt(playlist['trackCount']),
    cloudTrackCount: asInt(playlist['cloudTrackCount']),
    shareCount: asInt(playlist['shareCount']),
    commentCount: asInt(playlist['commentCount']),
    subscribedCount: asInt(playlist['subscribedCount']),
    subscribed: playlist['subscribed'] == true,
    tags: _tags(playlist['tags']),
    songs: songsWithPrivileges(playlist['tracks'], json['privileges']),
    songIds: songIdsOf(playlist['trackIds']),
  );
}

/// `/playlist/track/all` 的一页歌曲：`songs` 与 `privileges` 同样平行
List<Song> toPlaylistSongs(Map<dynamic, dynamic> json) =>
    songsWithPrivileges(json['songs'], json['privileges']);

List<String> _tags(Object? raw) {
  if (raw is! List) {
    return const <String>[];
  }
  return raw
      .whereType<String>()
      .map((String tag) => tag.trim())
      .where((String tag) => tag.isNotEmpty)
      .toList(growable: false);
}

/// 把平行的歌曲数组与 privileges 数组按下标并回成模型列表。
///
/// privileges 缺失或比歌曲短时，缺的那几首按没有音质信息处理（不会错位，
/// 因为上游两个数组永远同长同序）。
List<Song> songsWithPrivileges(Object? rawSongs, Object? rawPrivileges) {
  if (rawSongs is! List) {
    return const <Song>[];
  }
  final List<Object?> privileges = rawPrivileges is List
      ? rawPrivileges
      : const <Object?>[];
  final List<Song> songs = <Song>[];
  for (int index = 0; index < rawSongs.length; index += 1) {
    final Map<dynamic, dynamic>? json = asMap(rawSongs[index]);
    if (json == null) {
      continue;
    }
    final Map<dynamic, dynamic>? privilege = index < privileges.length
        ? asMap(privileges[index])
        : null;
    final Song? song = toSong(json, privilege: privilege);
    if (song != null) {
      songs.add(song);
    }
  }
  return List<Song>.unmodifiable(songs);
}

/// `trackIds[].id` → 完整歌曲 id 列表
List<int> songIdsOf(Object? raw) {
  if (raw is! List) {
    return const <int>[];
  }
  return raw
      .whereType<Map>()
      .map((Map item) => asInt(item['id']))
      .where((int id) => id > 0)
      .toList(growable: false);
}
