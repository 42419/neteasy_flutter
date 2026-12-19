import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../viewmodels/playlist.dart';
import '../../../viewmodels/profile_summary.dart';
import '../../../viewmodels/user_profile.dart';
import 'profile_action_rows.dart';
import 'profile_playlist_row.dart';
import 'profile_record_row.dart';

/// 「我的」页一个歌单小标签下的内容。
///
/// 用 [SliverFixedExtentList] 按需构建：歌单再多也只创建视口附近的
/// [ProfilePlaylistRow]，不再把所有行一次性塞进 Column。
/// 放在 [NestedScrollView] body 的 PageView 页里，由外层滚动与下拉刷新协调；
/// 顶部 [SliverOverlapInjector] 把吸顶标签栏占掉的布局高度让出来。
class ProfilePlaylistList extends StatelessWidget {
  const ProfilePlaylistList({
    super.key,
    required this.storageKey,
    required this.data,
    required this.user,
    required this.index,
    required this.bottomPadding,
    required this.overlapHandle,
    required this.onHeartMode,
  });

  /// 交给内部 CustomScrollView 的缓存键：只在这三个小标签之间保留滚动位置，
  /// 从「音乐」切到别的顶栏标签再回来时由调用方换新键归零。
  final Key storageKey;

  final ProfileSummary data;
  final UserProfile user;

  /// 0 近期 / 1 创建 / 2 收藏，与 [ProfileSummary.playlistsFor] 一致
  final int index;

  /// 列表最后的留白（底栏 + 16dp）
  final double bottomPadding;

  /// 吸顶标签栏的 overlap handle，让首行从标签栏下面开始。
  final SliverOverlapAbsorberHandle overlapHandle;

  /// 「心动模式」胶囊的回调（功能未实现，页面只弹提示）
  final VoidCallback onHeartMode;

  @override
  Widget build(BuildContext context) {
    final List<Playlist> playlists = data.playlistsFor(index);
    return CustomScrollView(
      key: storageKey,
      // 内层必须 clamping：Bouncing 会把下拉的负向位移吃在自己身上，
      // NestedScrollView 就不会把它转给外层的 Bouncing 滚动视图（下拉刷新失效）。
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      slivers: <Widget>[
        SliverOverlapInjector(handle: overlapHandle),
        SliverFixedExtentList(
          itemExtent: AppTheme.listRowHeight,
          delegate: SliverChildBuilderDelegate(
            (BuildContext context, int i) => ProfilePlaylistRow(
              playlist: playlists[i],
              onHeartMode: onHeartMode,
            ),
            childCount: playlists.length,
          ),
        ),
        if (index == 0)
          SliverToBoxAdapter(
            child: ProfileRecordRow(user: user, data: data),
          ),
        const SliverToBoxAdapter(child: ProfileActionRows()),
        SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
      ],
    );
  }
}
