import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../components/cover_thumb.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_event.dart';
import '../image_viewer_page.dart';
import 'expandable_text.dart';
import 'feed_vip_badge.dart';

/// 动态详情上半部分：作者行 + 正文（含话题）+ 配图。
///
/// 三块原来散在 `EventDetailPage` 的 `_buildAuthor` / `_buildText` / `_buildPics`，
/// 都是纯展示、不碰页面状态，所以整块搬出来。
class EventBody extends StatelessWidget {
  const EventBody({super.key, required this.event});

  final FeedEvent event;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: _buildAuthor(colors),
        ),
        if (event.text.isNotEmpty) _buildText(colors),
        if (event.pics.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _buildPics(),
          ),
      ],
    );
  }

  Widget _buildAuthor(AppColors colors) {
    final String meta = <String>[
      formatRelativeTime(event.timeMs),
      event.location,
    ].where((String part) => part.isNotEmpty).join(' ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ClipOval(
          child: SizedBox(
            width: 40,
            height: 40,
            child: event.user.avatarUrl.isEmpty
                ? ColoredBox(color: colors.placeholder)
                : CoverImage(url: event.user.avatarUrl, logicalWidth: 40),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      event.user.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (event.user.vipLevel > 0) ...<Widget>[
                    const SizedBox(width: 6),
                    FeedVipBadge(user: event.user),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                meta,
                style: AppTheme.tabularNumbers(
                  TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 正文 + 话题：话题和列表一样从正文里摘出来，放在最下面一行
  Widget _buildText(AppColors colors) {
    final ({String body, List<String> topics}) parts = splitTopics(event.text);
    final TextStyle bodyStyle = TextStyle(
      fontSize: 15,
      height: 1.5,
      color: colors.textPrimary,
    );
    final TextStyle linkStyle = TextStyle(
      fontSize: 15,
      height: 1.5,
      color: colors.linkText,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (parts.body.isNotEmpty) Text(parts.body, style: bodyStyle),
          if (parts.topics.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: parts.body.isEmpty ? 0 : 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  for (final String topic in parts.topics)
                    Text(topic, style: linkStyle),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 配图：和列表一样按固定宽度展示，点开进大图页（同样走容器变换）
  Widget _buildPics() {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final (int index, FeedPic pic) in event.pics.indexed)
          OpenContainer(
            closedColor: AppTheme.transparent,
            closedElevation: 0,
            closedShape: const RoundedRectangleBorder(),
            openColor: AppTheme.viewerBackground,
            middleColor: AppTheme.viewerBackground,
            openBuilder: (BuildContext context, VoidCallback _) =>
                ImageViewerPage(event: event, initialIndex: index),
            closedBuilder: (BuildContext context, VoidCallback open) =>
                GestureDetector(
                  onTap: open,
                  child: CoverThumb(url: pic.url, size: 108, crop: false),
                ),
          ),
      ],
    );
  }
}
