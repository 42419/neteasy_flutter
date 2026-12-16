import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../routes/app_nav.dart';
import '../../../utils/feed_pic_urls.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import '../../../viewmodels/feed_event.dart';
import 'expandable_text.dart';
import 'feed_share_card.dart';

/// 动态详情的上半部分：全宽图集 + 标题/正文/话题 + 时间地点。
///
/// 图下圆点指示；作者信息在详情页顶栏里，正文区不再重复头像行。
class EventBody extends StatefulWidget {
  const EventBody({super.key, required this.event});

  final FeedEvent event;

  @override
  State<EventBody> createState() => _EventBodyState();
}

class _EventBodyState extends State<EventBody> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedEvent event = widget.event;
    final ({String body, List<String> topics}) parts = splitTopics(event.text);
    final String meta = <String>[
      formatFeedTime(event.timeMs),
      event.location,
    ].where((String part) => part.isNotEmpty).join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (event.pics.isNotEmpty) ...<Widget>[
          _buildGallery(context, event.pics, colors),
          if (event.pics.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < event.pics.length; i++)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == _page ? AppTheme.highlight : colors.divider,
                      ),
                    ),
                ],
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (event.title.isNotEmpty) ...<Widget>[
                Text(
                  event.title,
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                if (parts.body.isNotEmpty || parts.topics.isNotEmpty)
                  const SizedBox(height: 8),
              ],
              if (parts.body.isNotEmpty)
                Text(
                  parts.body,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: colors.textPrimary,
                  ),
                ),
              if (parts.topics.isNotEmpty) ...<Widget>[
                if (parts.body.isNotEmpty) const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: <Widget>[
                    for (final String topic in parts.topics)
                      Text(
                        topic,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: colors.linkText,
                        ),
                      ),
                  ],
                ),
              ],
              if (event.playlist != null || event.song != null) ...<Widget>[
                const SizedBox(height: 12),
                if (event.playlist != null)
                  FeedShareCard(
                    coverUrl: event.playlist!.coverUrl,
                    title: '歌单: ${event.playlist!.name}',
                    subtitle: event.user.displayName.isEmpty
                        ? ''
                        : 'by ${event.user.displayName}',
                  ),
                if (event.song != null)
                  FeedShareCard(
                    coverUrl: event.song!.coverUrl,
                    title: event.song!.name,
                    subtitle: event.song!.artist,
                  ),
              ],
              if (meta.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGallery(
    BuildContext context,
    List<FeedPic> pics,
    AppColors colors,
  ) {
    final FeedPic first = pics[_page.clamp(0, pics.length - 1)];
    final double ratio = first.aspectRatio;
    return Stack(
      children: <Widget>[
        AspectRatio(
          aspectRatio: ratio,
          child: PageView.builder(
            controller: _controller,
            itemCount: pics.length,
            onPageChanged: (int index) => setState(() => _page = index),
            itemBuilder: (BuildContext context, int index) {
              final String url = FeedPicUrls.preview(pics[index]);
              final Widget image = url.isEmpty
                  ? ColoredBox(color: colors.placeholder)
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      httpHeaders: AppConstants.coverHeaders,
                      memCacheWidth: 1080,
                      fadeInDuration: const Duration(milliseconds: 120),
                      placeholder: (BuildContext context, String _) =>
                          ColoredBox(color: colors.placeholder),
                      errorWidget: (BuildContext context, String _, Object _) =>
                          ColoredBox(color: colors.placeholder),
                    );
              return GestureDetector(
                onTap: () => AppNav.openImageViewer(
                  context,
                  event: widget.event,
                  initialIndex: index,
                  heroPrefix: 'detail',
                ),
                child: index == _page
                    ? Hero(
                        tag: FeedPicUrls.heroTag(
                          widget.event.id,
                          index,
                          prefix: 'detail',
                        ),
                        child: image,
                      )
                    : image,
              );
            },
          ),
        ),
        if (pics.length > 1)
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.mediaScrim,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${_page + 1}/${pics.length}',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: colors.onMedia,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
