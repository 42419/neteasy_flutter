import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

import '../pages/daily/daily_recommend_page.dart';
import '../components/cover_image.dart';
import '../pages/follow/event_detail_page.dart';
import '../pages/follow/image_viewer_page.dart';
import '../pages/login/login_view.dart';
import '../pages/playlist/playlist_detail_page.dart';
import '../pages/playlist/playlist_intro_page.dart';
import '../viewmodels/feed_event.dart';
import '../viewmodels/playlist.dart';
import '../viewmodels/playlist_detail.dart';
import '../utils/cover_palette.dart';

/// 资源的种类。入口只知道「这是个歌单」，具体开哪个页面由 [AppNav] 决定。
enum ResourceKind { playlist, album, artist, user, mv }

/// 全应用的页面入口。
///
/// 为什么集中：`MaterialPageRoute` 散在各页面时，一改转场、双栏布局或加深链，
/// 就要挨个调用点改。集中后只改这里——但**新代码必须走这里**，否则又会散回去。
///
/// 目前只有四个页面有入口（搜索、登录、每日推荐、动态详情）。
/// 命名路由表也登记了同样四条，给以后的通知点击 / 深链用。
class AppNav {
  AppNav._();

  /// 推一个普通页面。以后要上双栏或统一转场，只改这一处。
  static Future<T?> openDetail<T>(BuildContext context, WidgetBuilder builder) {
    return Navigator.of(context)
        .push<T>(MaterialPageRoute<T>(builder: builder));
  }

  static Future<void> openLogin(BuildContext context) =>
      openDetail<void>(context, (BuildContext _) => const LoginView());

  static Future<void> openDaily(BuildContext context) =>
      openDetail<void>(context, (BuildContext _) => const DailyRecommendPage());

  static Future<void> openEventDetail(
    BuildContext context,
    FeedEvent event, {
    bool atComments = false,
  }) {
    // 显式给路由过渡：左上角返回和系统返回走同一段淡入上移
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) => EventDetailPage(event: event, openAtComments: atComments),
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) {
              final CurvedAnimation curved = CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.04),
                    end: Offset.zero,
                  ).animate(curved),
                  child: child,
                ),
              );
            },
      ),
    );
  }

  /// 歌单详情。列表页带 [preview] 进来时，详情还没到也能先铺头部。
  static Future<void> openPlaylist(
    BuildContext context, {
    required int id,
    Playlist? preview,
  }) {
    // 先在后台把封面主题色算起来（按 URL 缓存），进页面时基本就有色了
    final String cover = preview?.coverUrl ?? '';
    if (cover.isNotEmpty) {
      // 和歌单页头部封面用同一档位（列表卡 150dp），命中同一份缓存文件
      unawaited(
        CoverPalette.themeColor(
          CoverImage.displayUrl(cover, logicalWidth: 150),
          diskPreset: CoverImage.presets(150),
        ),
      );
    }
    return openDetail<void>(
      context,
      (BuildContext _) => PlaylistDetailPage(playlistId: id, preview: preview),
    );
  }

  /// 关注流配图的大图页：透明路由，下滑关闭时能透出下面的列表页。
  ///
  /// 以前用 `OpenContainer`：打开动画是没问题，但它是按点击的那张缩略图做
  /// 关闭变换的——滑到第 N 张再下滑，会反着变回第一张。改成透明 PageRoute
  /// 后下滑只做自己的位移/淡出，不再绑定某张缩略图。
  static Future<void> openImageViewer(
    BuildContext context, {
    required FeedEvent event,
    int initialIndex = 0,
    String heroPrefix = 'feed',
  }) {
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: AppTheme.transparent,
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
            ) => ImageViewerPage(
              event: event,
              initialIndex: initialIndex,
              heroPrefix: heroPrefix,
            ),
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) {
              // 图片本身的位移/缩放交给 Hero，这里只做整体淡入淡出
              return FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
                child: child,
              );
            },
      ),
    );
  }

  /// 歌单介绍页（详情页点简介那一行进入）。
  static Future<void> openPlaylistIntro(
    BuildContext context, {
    required PlaylistDetail detail,
    Color? themeColor,
    String? coverUrl,
  }) {
    return openDetail<void>(
      context,
      (BuildContext _) => PlaylistIntroPage(
        detail: detail,
        themeColor: themeColor,
        coverUrl: coverUrl,
      ),
    );
  }

  /// 按资源类型打开对应页面，返回是否真的打开了。
  ///
  /// 现在这五种页面都还没做，所以一律返回 false、由调用方给一句提示。
  /// **加页面时只改这里的一行**，不要回到各个入口各写一遍 push——
  /// 详情页一旦有 5 个以上入口，写法就会分叉。
  static bool openResource(
    BuildContext context,
    ResourceKind kind, {
    required int id,
    String title = '',
  }) {
    switch (kind) {
      case ResourceKind.playlist:
        openPlaylist(context, id: id);
        return true;
      case ResourceKind.album:
      case ResourceKind.artist:
      case ResourceKind.user:
      case ResourceKind.mv:
        return false;
    }
  }
}
