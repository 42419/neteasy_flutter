import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_thumb.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/song.dart';
import '../../../components/vip_badge.dart';

/// 歌单详情页的歌曲行（62dp）：封面 44 + 歌名 16sp + 角标/歌手 13sp + ⋮。
///
/// 几何（406.67dp 宽的屏）：封面 (16, +9)；歌名 left 70、+12、行盒 20；
/// 第二行 +35、行盒 15；VIP 徽章 18×12、音质标签 39×12；⋮ 22×22、右边距 16。
class PlaylistSongRow extends StatelessWidget {
  const PlaylistSongRow({
    super.key,
    required this.song,
    required this.playing,
    required this.onTap,
    required this.onMore,
  });

  final Song song;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onMore;

  static const double rowHeight = 62;
  static const double coverSize = 44;

  String get _meta {
    if (song.albumName.isEmpty) {
      return song.artist;
    }
    return '${song.artist} - ${song.albumName}';
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String quality = song.qualityLabel;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: rowHeight,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 16),
          child: Row(
            children: <Widget>[
              CoverThumb(url: song.coverUrl, size: coverSize, radius: 4),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      song.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.25,
                        color: playing ? AppTheme.brand : colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: <Widget>[
                        if (song.isVip) ...<Widget>[
                          const VipBadge(height: 12),
                          const SizedBox(width: 3),
                        ],
                        if (quality.isNotEmpty) ...<Widget>[
                          _QualityTag(label: quality),
                        ],
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            _meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 15 / 13,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onMore,
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: SvgPicture.asset(
                      AppConstants.moreIcon,
                      width: 4,
                      height: 18,
                      colorFilter: ColorFilter.mode(
                        colors.textSecondary,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 音质标签是 39×12 的金棕小图，这里用同尺寸的文字标签近似
class _QualityTag extends StatelessWidget {
  const _QualityTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final PlaylistColors palette = AppTheme.playlistOf(context);
    return Container(
      height: 12,
      padding: const EdgeInsets.symmetric(horizontal: 1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: palette.qualityTag, width: 0.6),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9, height: 1, color: palette.qualityTag),
      ),
    );
  }
}
