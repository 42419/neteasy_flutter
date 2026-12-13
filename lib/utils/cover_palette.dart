import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../constants/app_constants.dart';

/// 歌单详情页头部主题色。
///
/// 官方算法没有公开，这里是按真机采样反推的近似：
/// - 在封面里按饱和度加权投票，取票数最高的 10° 色相桶作为 H；
/// - 固定 S≈0.16、L=0.33（实测「2026热曲」底 (96,96,71) 与默认黑心封面
///   灰 (84,84,84) 的 L 都是 0.33，不随封面亮度变）；
/// - 封面几乎没有彩色（例如「我喜欢的音乐」默认黑底白心封面）时退化成中性灰。
///
/// 取色用的是**封面图已经下载好的缓存文件**（调用方传 `CoverImage.displayUrl`
/// 算出的完整 URL，和真正显示的图同一个缓存 key），所以不会为取色多发请求；
/// 只按 64px 解码后再统计。
class CoverPalette {
  CoverPalette._();

  static const double _minSaturation = 0.15;
  static const double _fixedSaturation = 0.16;

  /// 官方头部底色明度固定在这一档
  static const double _fixedLightness = 0.33;

  /// 取色只要 64×64：解码小图，统计一次就够
  static const int _sampleSize = 64;

  static final Map<String, Color> _cache = <String, Color>{};
  static final Map<String, Future<Color?>> _pending =
      <String, Future<Color?>>{};

  /// 按封面 URL（`CoverImage.displayUrl` 的结果）取主题色；失败返回 null。
  ///
  /// [diskPreset] 要和真正显示这张图时的 `maxWidthDiskCache` 一致：
  /// CachedNetworkImage 会把**缩放后的图**写进磁盘缓存，传不一样的尺寸会
  /// 找不到同一个缓存文件，又得重新下一次。
  static Future<Color?> themeColor(String url, {int? diskPreset}) {
    final String key = url.trim();
    if (key.isEmpty) {
      return Future<Color?>.value(null);
    }
    final Color? cached = _cache[key];
    if (cached != null) {
      return Future<Color?>.value(cached);
    }
    return _pending.putIfAbsent(
      key,
      () => _compute(key, diskPreset).whenComplete(() => _pending.remove(key)),
    );
  }

  static Future<Color?> _compute(String url, int? diskPreset) async {
    try {
      // 缓存管理器和 CachedNetworkImage 是同一个：图已经显示过的话这里直接读文件
      // 注意要用 getImageFile + 同样尺寸：显示用的是缩放后的磁盘缓存文件，
      // 直接 getSingleFile(原始 URL) 会另下一个原图，颜色就会慢一拍
      final BaseCacheManager manager = DefaultCacheManager();
      late final File file;
      if (manager is ImageCacheManager) {
        // getImageFile 是 Stream：前面可能还有下载进度事件，只取文件事件
        final FileInfo info = await manager
            .getImageFile(
              url,
              maxWidth: diskPreset,
              maxHeight: diskPreset,
              headers: AppConstants.coverHeaders,
            )
            .where((FileResponse response) => response is FileInfo)
            .cast<FileInfo>()
            .first
            .timeout(const Duration(seconds: 8));
        file = info.file;
      } else {
        file = await manager
            .getSingleFile(url, headers: AppConstants.coverHeaders)
            .timeout(const Duration(seconds: 8));
      }
      final Uint8List bytes = await file.readAsBytes();
      final ui.Codec codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: _sampleSize,
        targetHeight: _sampleSize,
      );
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ui.Image image = frame.image;
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final int width = image.width;
      final int height = image.height;
      image.dispose();
      codec.dispose();
      if (data == null) {
        return null;
      }
      final Color? color = fromPixels(data.buffer.asUint8List(), width, height);
      if (color != null) {
        _cache[url] = color;
      }
      return color;
    } catch (error) {
      debugPrint('CoverPalette: 取色失败 $url -> $error');
      return null;
    }
  }

  /// 从 RGBA 像素算主题色；单独暴露给单测。
  static Color? fromPixels(Uint8List rgba, int width, int height) {
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return null;
    }
    final List<double> hueVotes = List<double>.filled(36, 0);
    int count = 0;
    double colourWeight = 0;
    for (int i = 0; i + 3 < rgba.length; i += 4) {
      final int a = rgba[i + 3];
      if (a < 40) {
        continue;
      }
      final double r = rgba[i] / 255;
      final double g = rgba[i + 1] / 255;
      final double b = rgba[i + 2] / 255;
      final double maxC = math.max(r, math.max(g, b));
      final double minC = math.min(r, math.min(g, b));
      final double delta = maxC - minC;
      final double saturation = maxC <= 0 ? 0 : delta / maxC;
      count += 1;
      if (saturation < _minSaturation || maxC < 0.12) {
        continue;
      }
      double hue;
      if (maxC == r) {
        hue = 60 * (((g - b) / delta) % 6);
      } else if (maxC == g) {
        hue = 60 * (((b - r) / delta) + 2);
      } else {
        hue = 60 * (((r - g) / delta) + 4);
      }
      if (hue < 0) {
        hue += 360;
      }
      final int bin = (hue / 10).floor().clamp(0, 35);
      hueVotes[bin] += saturation;
      colourWeight += saturation;
    }
    if (count == 0) {
      return null;
    }
    // 彩色像素太少：官方对这种封面给中性灰
    if (colourWeight < 2) {
      return HSLColor.fromAHSL(1, 0, 0, _fixedLightness).toColor();
    }
    int bestBin = 0;
    for (int i = 1; i < hueVotes.length; i += 1) {
      if (hueVotes[i] > hueVotes[bestBin]) {
        bestBin = i;
      }
    }
    final double hue = bestBin * 10 + 5;
    return HSLColor.fromAHSL(
      1,
      hue,
      _fixedSaturation,
      _fixedLightness,
    ).toColor();
  }
}
