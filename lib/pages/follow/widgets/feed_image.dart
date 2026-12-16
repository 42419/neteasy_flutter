import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/feed_pic_urls.dart';
import '../../../viewmodels/feed_event.dart';

/// 动态配图：取原图的低分辨率版本（`?imageView&thumbnail=1080x0`，保持原比例），
/// 展示时用 `BoxFit.cover`，不会留空白边。
///
/// 列表（单图/多图格子）、动态详情图集和大图页预览共用同一个 URL，
/// 列表读过的图打开大图时直接命中缓存；只有点「原图」才重新下高清原文件。
class FeedPicImage extends StatelessWidget {
  const FeedPicImage({
    super.key,
    required this.pic,
    required this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AppTheme.radiusCard),
    ),
    this.memCacheWidth = 720,
  });

  final FeedPic pic;
  final double width;
  final double height;

  /// 圆角：多图只在外圈边角有圆角，靠内的角传 0
  final BorderRadius borderRadius;
  final int? memCacheWidth;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final String url = FeedPicUrls.preview(pic);
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: colors.placeholder),
            if (url.isNotEmpty)
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: memCacheWidth,
                httpHeaders: AppConstants.coverHeaders,
                fadeInDuration: const Duration(milliseconds: 120),
                placeholder: (BuildContext context, String _) =>
                    const SizedBox.shrink(),
                errorWidget: (BuildContext context, String _, Object _) =>
                    const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}

/// 单图在正文栏里按原比例放到最大（高不超过 [maxHeight]），图本身不留边。
class FeedImage extends StatelessWidget {
  const FeedImage({super.key, required this.pic, this.maxHeight = 300});

  final FeedPic pic;

  /// 高度上限；9:16 的图约 170×302dp，封顶 300
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double limitWidth = constraints.maxWidth;
        final double ratio = pic.aspectRatio;
        final double byHeight = maxHeight * ratio;
        final double width = byHeight < limitWidth ? byHeight : limitWidth;
        final double height = width / ratio;
        return FeedPicImage(
          pic: pic,
          width: width,
          height: height,
          memCacheWidth: 1080,
        );
      },
    );
  }
}
