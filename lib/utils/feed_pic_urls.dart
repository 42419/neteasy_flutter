import '../components/cover_image.dart';
import '../viewmodels/feed_event.dart';

/// 动态配图的取图地址。列表、动态详情图集和大图页共用，保证同一张预览图
/// 只下一次：列表里读过，点开大图直接从缓存复用。
///
/// - 预览：原始地址 + `imageView&thumbnail=1080x0`（等比缩到 1080 宽、不裁图）
/// - 原图：只在点右上角「原图」时才用
class FeedPicUrls {
  const FeedPicUrls._();

  /// 预览档宽度：列表格子和查看器全屏装下都够用，相对原图仍是低分辨率
  static const int previewWidth = 1080;

  /// 预览图地址（原比例、不裁剪）
  static String preview(FeedPic pic) {
    final String origin = pic.originUrl.isNotEmpty ? pic.originUrl : pic.url;
    final String normalized = CoverImage.normalizeCoverUrl(origin);
    if (normalized.isEmpty || normalized.contains('?')) {
      return normalized;
    }
    return '$normalized?imageView&thumbnail=${previewWidth}x0';
  }

  /// 列表/详情图集与大图页共用元素的 Hero 标签（按动态 + 下标区分）。
  /// [prefix] 区分来源：关注流缩略图用 `feed`，动态详情图集用 `detail`。
  /// 两边用不同前缀，打开详情页时不会误触发图片的 Hero 过渡；打开大图页时
  /// 按来源对应到正在点击的那张图，关闭时也回到当前页对应的那张缩略图。
  static String heroTag(int eventId, int index, {String prefix = 'feed'}) =>
      '$prefix-pic-$eventId-$index';

  /// 原图地址；不等比缩放，直接拿原文件
  static String origin(FeedPic pic) {
    final String origin = pic.originUrl.isNotEmpty ? pic.originUrl : pic.url;
    return CoverImage.normalizeCoverUrl(origin);
  }
}
