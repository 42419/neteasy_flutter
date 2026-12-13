import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';

import '../../components/app_toast.dart';
import '../../components/cover_image.dart';
import '../../constants/app_constants.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/playlist_detail.dart';

/// 歌单介绍页：从歌单详情点「简介」那一行进来。
///
/// 官方版式（真机截图量测）：整屏是封面主色的上深下浅渐变，中间 168dp 大封面、
/// 16sp 标题、22dp 高的小标签、居中的简介，底部 176×46 的「保存封面」。
/// 保存走系统相册：下载**原图原分辨率**后写进相册 `neteasy`（不存在会自动建）。
class PlaylistIntroPage extends StatefulWidget {
  const PlaylistIntroPage({
    super.key,
    required this.detail,
    this.themeColor,
    this.coverUrl,
  });

  final PlaylistDetail detail;

  /// 从歌单详情页带过来的封面主题色：背景渐变按它算（同色相/饱和度两档明度）
  final Color? themeColor;

  /// 列表页/详情页头部已经在显示的那张封面（同一个缓存 URL）：
  /// 大封面直接复用它，不额外发请求；只有点「保存封面」时才去下原图
  final String? coverUrl;

  @override
  State<PlaylistIntroPage> createState() => _PlaylistIntroPageState();
}

class _PlaylistIntroPageState extends State<PlaylistIntroPage> {
  /// 相册名：按需求固定用 neteasy，不存在时 gal 会自动创建
  static const String _album = 'neteasy';

  bool _saving = false;

  Future<void> _saveCover() async {
    if (_saving) {
      return;
    }
    setState(() => _saving = true);
    try {
      final bool hasPermission = await Gal.hasPermission(toAlbum: true);
      if (!hasPermission) {
        final bool granted = await Gal.requestPermission(toAlbum: true);
        if (!granted) {
          if (mounted) {
            showAppToast(context, '没有相册权限，无法保存封面');
          }
          return;
        }
      }
      final Uint8List bytes = await _downloadOriginalCover();
      await Gal.putImageBytes(bytes, album: _album, name: _fileName());
      if (mounted) {
        showAppToast(context, '已保存到相册「$_album」');
      }
    } on GalException catch (error) {
      if (mounted) {
        showAppToast(context, '保存失败：${error.type.message}');
      }
    } catch (error) {
      debugPrint('保存封面失败: $error');
      if (mounted) {
        showAppToast(context, '保存失败，请稍后再试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// 下载原图：接口里的 coverImgUrl 去掉显示用的 `?param=` 就是原图地址
  Future<Uint8List> _downloadOriginalCover() async {
    final String normalized = CoverImage.normalizeCoverUrl(
      widget.detail.coverUrl,
    );
    final int queryIndex = normalized.indexOf('?');
    final String url = queryIndex >= 0
        ? normalized.substring(0, queryIndex)
        : normalized;
    if (url.isEmpty) {
      throw StateError('封面地址为空');
    }
    final Response<List<int>> response = await Dio().get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: AppConstants.coverHeaders,
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    final List<int>? data = response.data;
    if (data == null || data.isEmpty) {
      throw StateError('封面下载为空');
    }
    return Uint8List.fromList(data);
  }

  String _fileName() {
    final String title = widget.detail.displayTitle;
    final String safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
    final String trimmed = safe.length > 40 ? safe.substring(0, 40) : safe;
    return 'neteasy_${trimmed.isEmpty ? 'playlist' : trimmed}_${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final PlaylistColors palette = AppTheme.playlistOf(context);
    final double statusBar = MediaQuery.paddingOf(context).top;
    final double navBar = MediaQuery.paddingOf(context).bottom;
    final Color fallback = widget.themeColor ?? palette.headerFallback;
    final List<String> tags = widget.detail.tags
        .take(3)
        .toList(growable: false);
    final SystemUiOverlayStyle overlay = AppTheme.systemUiOverlayStyle(context)
        .copyWith(
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        backgroundColor: fallback,
        body: Stack(
          children: <Widget>[
            Positioned.fill(
              // 官方这页背景是封面主色的两档明度渐变（不是模糊图）
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: palette.introBackdropOf(fallback),
                ),
              ),
            ),
            // 顶栏只有返回，没有标题和搜索/更多
            Positioned(
              top: statusBar,
              left: 0,
              right: 0,
              height: 44,
              child: Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox(
                    width: 60,
                    height: 44,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 21),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SvgPicture.asset(
                          AppConstants.playlistBackIcon,
                          width: 11,
                          height: 18,
                          fit: BoxFit.contain,
                          colorFilter: ColorFilter.mode(
                            colors.onMedia,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: statusBar + 44,
              left: 0,
              right: 0,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 13.33, bottom: 120),
                child: Column(
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 168,
                        height: 168,
                        child: CoverImage(
                          url: widget.coverUrl ?? widget.detail.coverUrl,
                          // 和列表卡同档（450px），命中首页已经下好的那份缓存
                          logicalWidth: 150,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        widget.detail.displayTitle,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 20 / 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onMedia,
                        ),
                      ),
                    ),
                    if (tags.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 26),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          for (int i = 0; i < tags.length; i += 1) ...<Widget>[
                            if (i > 0) const SizedBox(width: 8),
                            Container(
                              height: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: palette.pillFill,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                tags[i],
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onMedia,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                    if (widget.detail.description.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          widget.detail.description,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: colors.onMediaSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: navBar + 85.33,
              child: Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _saving ? null : _saveCover,
                  child: Container(
                    width: 176,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: palette.pillFill,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.onMedia,
                            ),
                          )
                        : Text(
                            '保存封面',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.onMedia,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
