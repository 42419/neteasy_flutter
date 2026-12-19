import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../components/app_toast.dart';
import '../../components/cover_image.dart';
import '../../components/viewer_close_button.dart';
import '../../constants/app_constants.dart';
import '../../theme/app_theme.dart';
import '../../utils/feed_pic_urls.dart';
import '../../viewmodels/feed_event.dart';
import 'image_origin_cache.dart';
import 'widgets/feed_action_count.dart';
import 'widgets/feed_vip_badge.dart';
import 'widgets/viewer_comment_sheet.dart';

/// 动态配图的大图页。
///
/// 三条内容要求：
/// - 打开时**不加载原图**，用 `thumbnail=1080x0` 的等比预览（不裁剪）
/// - 右上角「原图」按了才去下 [FeedPic.originUrl]，下载完按钮就收起来；
///   这张图以后从列表再点开，直接按原图显示、不再出现按钮（[ImageOriginCache]）
/// - 预览和原图都走 `cached_network_image` 的磁盘缓存，返回再进不重下
///
/// 交互用 `extended_image`：多图左右滑、双击放大/还原、下滑关闭；
/// 顶栏与底栏仍叠在页面上，下滑时渐隐。
class ImageViewerPage extends StatefulWidget {
  const ImageViewerPage({
    super.key,
    required this.event,
    this.initialIndex = 0,
    this.heroPrefix = 'feed',
  });

  final FeedEvent event;
  final int initialIndex;

  /// Hero 标签前缀：关注流缩略图 `feed`、动态详情图集 `detail`
  final String heroPrefix;

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage>
    with SingleTickerProviderStateMixin {
  List<FeedPic> get _pics => widget.event.pics;

  late int _index;

  /// 已经切到原图的页（按页记，滑走再滑回来仍按原图显示）
  final Set<int> _originPages = <int>{};

  /// 每页的失败重试次数：作为图片 key 的一部分，重建状态重新加载
  final Map<int, int> _retries = <int, int>{};

  /// 已创建过的原图 provider：原图还在下载/解码时退出页面，
  /// ExtendedImage 的 clearMemoryCacheWhenDispose 只看到 pending 不会 evict；
  /// 这里兜底清掉，避免加载完成后那张大图留在 imageCache 里。
  final Set<ImageProvider<Object>> _originProviders = <ImageProvider<Object>>{};

  late final ExtendedPageController _pageController;

  /// 滑动退出时的状态：Hero 退场动画要靠它拿当前拖拽的位移与缩放
  final GlobalKey<ExtendedImageSlidePageState> _slideKey =
      GlobalKey<ExtendedImageSlidePageState>();

  /// 下滑时顶栏/底栏的透明度
  final ValueNotifier<double> _chromeOpacity = ValueNotifier<double>(1.0);

  /// 双击放大/还原的动画
  late final AnimationController _doubleTapController;
  ExtendedImageGestureState? _doubleTapState;
  Offset? _doubleTapPosition;
  double _doubleTapFrom = 1;
  double _doubleTapTo = 1;

  /// 顶栏高度（不含状态栏），与动态详情页一致
  static const double _barHeight = 56;

  @override
  void initState() {
    super.initState();
    _index = _pics.isEmpty ? 0 : widget.initialIndex.clamp(0, _pics.length - 1);
    _pageController = ExtendedPageController(initialPage: _index);
    for (int i = 0; i < _pics.length; i++) {
      if (ImageOriginCache.isLoaded(_pics[i].originUrl)) {
        _originPages.add(i);
      }
    }
    _doubleTapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onDoubleTapTick);
  }

  @override
  void dispose() {
    for (final ImageProvider<Object> provider in _originProviders) {
      unawaited(provider.evict());
    }
    _doubleTapController.dispose();
    _pageController.dispose();
    _chromeOpacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 透明路由 + 透明页面：下滑时由 SlidePage 的黑色底板渐隐，透出下面的列表
      backgroundColor: _pics.isEmpty
          ? AppTheme.viewerBackground
          : AppTheme.transparent,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: _pics.isEmpty
                ? const SizedBox.shrink()
                : _buildGallery(context),
          ),
          // 必须定位：Stack 里只要有非定位子节点，整页高度就按它算
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _fadeChrome(_buildTopBar(context)),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _fadeChrome(_buildFooter(context)),
          ),
        ],
      ),
    );
  }

  Widget _fadeChrome(Widget child) {
    return ValueListenableBuilder<double>(
      valueListenable: _chromeOpacity,
      builder: (BuildContext context, double opacity, Widget? inner) =>
          Opacity(opacity: opacity, child: inner),
      child: child,
    );
  }

  // ---------- 图区：extended_image 滑动关闭 + 分页 + 手势缩放 ----------

  Widget _buildGallery(BuildContext context) {
    return ExtendedImageSlidePage(
      key: _slideKey,
      // 只认竖向拖拽；横向留给图集翻页
      slideAxis: SlideAxis.vertical,
      // 只动图片、底板单独渐隐（onlyImage），
      // 页面背景保持透明，拖拽时能透出下面的列表
      slideType: SlideType.onlyImage,
      slidePageBackgroundHandler: (Offset offset, Size pageSize) {
        // 越往下拉底板越透，但始终是纯黑体系，不露主题底色
        final double opacity = (1 - offset.dy.abs() / (pageSize.height / 2))
            .clamp(0.0, 1.0);
        return AppTheme.faded(AppTheme.viewerBackground, opacity);
      },
      onSlidingPage: _onSliding,
      child: ExtendedImageGesturePageView.builder(
        controller: _pageController,
        itemCount: _pics.length,
        onPageChanged: _onPageChanged,
        itemBuilder: _buildPage,
      ),
    );
  }

  void _onSliding(ExtendedImageSlidePageState state) {
    if (!mounted) {
      return;
    }
    final double height = state.pageSize.height;
    final double progress = (state.offset.dy.abs() / (height * 0.18)).clamp(
      0.0,
      1.0,
    );
    final double next = 1 - progress;
    if ((_chromeOpacity.value - next).abs() > 0.001) {
      _chromeOpacity.value = next;
    }
  }

  void _onPageChanged(int page) {
    _doubleTapController.stop();
    _doubleTapState = null;
    if (!mounted) {
      return;
    }
    setState(() => _index = page);
  }

  Widget _buildPage(BuildContext context, int index) {
    final FeedPic pic = _pics[index];
    final bool useOrigin = _originPages.contains(index);
    final String url = useOrigin
        ? FeedPicUrls.origin(pic)
        : FeedPicUrls.preview(pic);
    final Widget content;
    if (url.isEmpty) {
      content = _ViewerError(onRetry: () => _retry(index));
    } else {
      // 预览 URL 和列表、详情图集同一个（1080x0，等比原图），磁盘缓存直接命中；
      // 只有点「原图」才取原文件
      final CachedNetworkImageProvider networkProvider =
          CachedNetworkImageProvider(url, headers: AppConstants.coverHeaders);
      // 原图可能是 4000×6000（RGBA 约 96MB），不能整张留在默认 100MB
      // 的 imageCache 里。按屏宽 2 倍像素解码（保留 4× 手势缩放的一半
      // 细节），离开页面时再清掉这一份内存缓存；预览图仍由磁盘/列表缓存复用。
      final int originDecodeWidth =
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context) *
                  2)
              .round();
      final ImageProvider<Object> provider = useOrigin
          ? ResizeImage(
              networkProvider,
              width: originDecodeWidth > 0 ? originDecodeWidth : 1,
            )
          : networkProvider;
      if (useOrigin) {
        _originProviders.add(provider);
      }
      content = ExtendedImage(
        key: ValueKey<String>(
          '$index-${_retries[index] ?? 0}-${useOrigin ? 'origin' : 'preview'}-$url',
        ),
        image: provider,
        fit: BoxFit.contain,
        mode: ExtendedImageMode.gesture,
        enableSlideOutPage: true,
        clearMemoryCacheWhenDispose: true,
        loadStateChanged: (ExtendedImageState state) =>
            _onLoadState(state, index: index, pic: pic, useOrigin: useOrigin),
        initGestureConfigHandler: (ExtendedImageState state) => GestureConfig(
          minScale: 1.0,
          maxScale: 4.0,
          initialScale: 1.0,
          inPageView: true,
          initialAlignment: InitialAlignment.center,
        ),
        onDoubleTap: _handleDoubleTap,
      );
    }
    // 只有当前这张挂 Hero：PageView 会把相邻页也留在树里，
    // 全部挂上会导致进出场时多张同时飞
    if (index != _index) {
      return content;
    }
    return _SlidingHero(
      tag: FeedPicUrls.heroTag(
        widget.event.id,
        index,
        prefix: widget.heroPrefix,
      ),
      slidePagekey: _slideKey,
      child: content,
    );
  }

  Widget? _onLoadState(
    ExtendedImageState state, {
    required int index,
    required FeedPic pic,
    required bool useOrigin,
  }) {
    switch (state.extendedImageLoadState) {
      case LoadState.loading:
        return _ViewerPlaceholder(imageUrl: FeedPicUrls.preview(pic));
      case LoadState.failed:
        return _ViewerError(onRetry: () => _retry(index));
      case LoadState.completed:
        // 原图真的解码出来才记账：下载失败的不算，下次还会给按钮
        if (useOrigin) {
          ImageOriginCache.markLoaded(pic.originUrl);
        }
        // 返回 null 让手势层接管完成图（缩放/平移/双击）
        return null;
    }
  }

  void _retry(int index) {
    setState(() {
      if (_originPages.remove(index)) {
        // 原图拉不下来就退回预览，同时撤销记账，下次还会给「原图」按钮
        ImageOriginCache.forget(_pics[index].originUrl);
      }
      _retries[index] = (_retries[index] ?? 0) + 1;
    });
  }

  // ---------- 双击放大 ----------

  void _handleDoubleTap(ExtendedImageGestureState state) {
    final double current = state.gestureDetails?.totalScale ?? 1.0;
    _doubleTapState = state;
    _doubleTapPosition = state.pointerDownPosition;
    _doubleTapFrom = current;
    _doubleTapTo = current > 1.05 ? 1.0 : 2.5;
    _doubleTapController
      ..stop()
      ..value = 0
      ..forward();
  }

  void _onDoubleTapTick() {
    final ExtendedImageGestureState? state = _doubleTapState;
    if (state == null || !state.mounted) {
      _doubleTapController.stop();
      return;
    }
    final double t = Curves.easeOutCubic.transform(_doubleTapController.value);
    state.handleDoubleTap(
      scale: _doubleTapFrom + (_doubleTapTo - _doubleTapFrom) * t,
      doubleTapPosition: _doubleTapPosition,
    );
  }

  // ---------- 顶栏 ----------

  Widget _buildTopBar(BuildContext context) {
    final FeedPic? pic = _currentPic;
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: _barHeight,
        child: Row(
          children: <Widget>[
            const SizedBox(width: 4),
            ViewerCloseButton(onTap: () => Navigator.of(context).pop()),
            const Spacer(),
            if (pic != null && !_originPages.contains(_index))
              _OriginButton(onTap: _loadOrigin),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }

  FeedPic? get _currentPic {
    if (_pics.isEmpty) {
      return null;
    }
    return _pics[_index.clamp(0, _pics.length - 1)];
  }

  /// 切原图：按钮立刻收起，加载中的占位由图自己显示；
  /// 失败时点提示会退回预览并让按钮重新出现
  void _loadOrigin() {
    setState(() => _originPages.add(_index));
  }

  // ---------- 图片地址 ----------

  // ---------- 底栏：正文一行 + 作者/点赞/评论/分享 ----------

  Widget _buildFooter(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final FeedEvent event = widget.event;
    // 底栏说明文字取标题（「咪也是拿到大芒果了😆」），没有标题才用正文
    final String caption = (event.title.isNotEmpty ? event.title : event.text)
        .replaceAll('\n', ' ')
        .trim();
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    color: colors.onMedia,
                  ),
                ),
              ),
            Row(
              children: <Widget>[
                ClipOval(
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: event.user.avatarUrl.isEmpty
                        ? ColoredBox(color: colors.placeholder)
                        : CoverImage(
                            url: event.user.avatarUrl,
                            logicalWidth: 36,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    event.user.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.2,
                      color: colors.onMedia,
                    ),
                  ),
                ),
                if (event.user.vipLevel > 0) ...<Widget>[
                  const SizedBox(width: 6),
                  FeedVipBadge(user: event.user),
                ],
                const Spacer(),
                FeedActionCount(
                  asset: event.liked
                      ? AppConstants.feedPraisedIcon
                      : AppConstants.feedPraiseIcon,
                  count: event.likedCount,
                  color: colors.onMedia,
                  iconSize: 24,
                  gap: 6,
                  fontSize: 15,
                  tinted: !event.liked,
                  onTap: () => showAppToast(context, '点赞暂未支持'),
                ),
                const SizedBox(width: 22),
                FeedActionCount(
                  asset: AppConstants.feedCommentIcon,
                  count: event.commentCount,
                  color: colors.onMedia,
                  iconSize: 24,
                  gap: 6,
                  fontSize: 15,
                  onTap: () => ViewerCommentSheet.show(context, event: event),
                ),
                const SizedBox(width: 22),
                GestureDetector(
                  onTap: () => showAppToast(context, '分享暂未支持'),
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SvgPicture.asset(
                        AppConstants.feedForwardIcon,
                        width: 24,
                        height: 24,
                        colorFilter: ColorFilter.mode(
                          colors.onMedia,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '分享',
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          color: colors.onMedia,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 加载态占位：直接复用列表里的同一张预览图（缓存里已有，进页面立刻有内容）
class _ViewerPlaceholder extends StatelessWidget {
  const _ViewerPlaceholder({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty) {
      return const SizedBox.expand();
    }
    return SizedBox.expand(
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.contain,
        httpHeaders: AppConstants.coverHeaders,
        fadeInDuration: const Duration(milliseconds: 120),
        placeholder: (BuildContext context, String _) =>
            const SizedBox.shrink(),
        errorWidget: (BuildContext context, String _, Object _) =>
            const SizedBox.shrink(),
      ),
    );
  }
}

/// 加载失败：整块可点重试（原图失败时还会退回预览）
class _ViewerError extends StatelessWidget {
  const _ViewerError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: GestureDetector(
        onTap: onRetry,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Text(
            '图片加载失败，点击重试',
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              color: AppTheme.colorsOf(context).onMediaSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 右上角「原图」：52×28 的描边胶囊，按下后自行收起
class _OriginButton extends StatelessWidget {
  const _OriginButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.viewerChipBorder),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              '原图',
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                color: colors.onMedia,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 带下滑修正的 Hero：退场时把 SlidePage 当前位移/缩放补进飞行起点。
///
/// 拖拽下滑松手 `pop` 时，`SlidePage` 还停留在手指拖出的位移/缩放上；
/// 普通 Hero 会从静止的整屏位置起飞。这里在退场飞行里把这段位移和缩放
/// 补回起点，松手后图片就从当前位置平滑飞回缩略图，而不是瞬间消失。
class _SlidingHero extends StatefulWidget {
  const _SlidingHero({
    required this.tag,
    required this.slidePagekey,
    required this.child,
  });

  final Object tag;
  final GlobalKey<ExtendedImageSlidePageState> slidePagekey;
  final Widget child;

  @override
  State<_SlidingHero> createState() => _SlidingHeroState();
}

class _SlidingHeroState extends State<_SlidingHero> {
  Tween<Rect?>? _rectTween;

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: widget.tag,
      createRectTween: (Rect? begin, Rect? end) {
        final Tween<Rect?> tween = RectTween(begin: begin, end: end);
        _rectTween = tween;
        return tween;
      },
      flightShuttleBuilder:
          (
            BuildContext flightContext,
            Animation<double> animation,
            HeroFlightDirection flightDirection,
            BuildContext fromHeroContext,
            BuildContext toHeroContext,
          ) {
            final Hero hero =
                (flightDirection == HeroFlightDirection.pop
                        ? fromHeroContext.widget
                        : toHeroContext.widget)
                    as Hero;
            if (_rectTween == null) {
              return hero.child;
            }
            if (flightDirection != HeroFlightDirection.pop) {
              return hero.child;
            }
            final ExtendedImageSlidePageState? slide =
                widget.slidePagekey.currentState;
            final bool fixTransform =
                slide != null &&
                (slide.offset != Offset.zero || slide.scale != 1.0);
            final Widget toHeroWidget = (toHeroContext.widget as Hero).child;
            return AnimatedBuilder(
              animation: animation,
              builder: (BuildContext buildContext, Widget? child) {
                Widget shuttle = Stack(
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  children: <Widget>[
                    Opacity(
                      opacity: 1 - animation.value,
                      child: UnconstrainedBox(
                        child: SizedBox(
                          width: _rectTween!.begin!.width,
                          height: _rectTween!.begin!.height,
                          child: toHeroWidget,
                        ),
                      ),
                    ),
                    Opacity(opacity: animation.value, child: hero.child),
                  ],
                );
                if (fixTransform) {
                  final Tween<Offset> offsetTween = Tween<Offset>(
                    begin: Offset.zero,
                    end: slide.offset,
                  );
                  final Tween<double> scaleTween = Tween<double>(
                    begin: 1.0,
                    end: slide.scale,
                  );
                  shuttle = Transform.translate(
                    offset: offsetTween.evaluate(animation),
                    child: Transform.scale(
                      scale: scaleTween.evaluate(animation),
                      child: shuttle,
                    ),
                  );
                }
                return shuttle;
              },
            );
          },
      child: widget.child,
    );
  }
}
