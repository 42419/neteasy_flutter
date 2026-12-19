import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';
import 'playlist_play_all_bar.dart';

/// 歌单详情页的折叠头（吸顶）。
///
/// - 顶栏 44；头部信息 216（封面 (20,+14) 114×114）；
/// - 白内容区圆角 8，其顶边从 301.33 随滚动上移到 85.33；
/// - 播放全部区 72，白区顶边到第一行歌曲之间就是这 72；
/// - 头部右侧一列（标题/作者/简介）**垂直居中于封面中线**。
///
/// 滚动行为逐帧对齐：白区顶边 1:1 跟随滚动、背景线性淡出到内容底色、
/// 顶栏标题在折叠最后约 12% 才淡入。
class PlaylistHeaderDelegate extends SliverPersistentHeaderDelegate {
  PlaylistHeaderDelegate({
    required this.statusBarHeight,
    required this.brightness,
    required this.coverUrl,
    required this.likedMusic,
    required this.subscribed,
    required this.themeColor,
    required this.title,
    required this.creatorName,
    required this.creatorAvatarUrl,
    required this.description,
    required this.playCount,
    required this.tag,
    required this.shareCount,
    required this.commentCount,
    required this.subscribedCount,
    required this.subtitle,
    required this.onBack,
    required this.onSearch,
    required this.onMore,
    required this.onShare,
    required this.onComment,
    required this.onCollect,
    required this.onDescription,
    required this.onPlayAll,
    required this.onFilter,
    required this.onDownload,
    required this.onMultiSelect,
    required this.pullDown,
  });

  final double statusBarHeight;

  /// 当前主题明暗。这个 delegate 会缓存整棵头部子树（顶栏、头部信息、
  /// 「播放全部」行），明暗切换时必须进 [shouldRebuild]，否则只有直接依赖
  /// Theme 的子组件会换色，外层底色仍停在旧主题，出现白字压浅底的错位，
  /// 要滚动触发重新 layout 才恢复。
  final Brightness brightness;

  /// 头部封面：普通歌单=歌单封面；我喜欢的音乐=第一首歌封面（再叠白心）
  final String coverUrl;
  final bool likedMusic;

  /// 当前账号是否已收藏这个歌单：收藏胶囊的图标中间换成对勾
  final bool subscribed;

  /// 头部背景主题色（由歌单封面算出来；null 时先用占位色）
  final Color? themeColor;

  final String title;
  final String creatorName;
  final String creatorAvatarUrl;
  final String description;
  final int playCount;

  /// 普通歌单作者行里的标签（第一个）；我喜欢的音乐为空
  final String tag;

  /// 详情未到时为 null：胶囊显示「分享/评论/收藏」文案
  final int? shareCount;
  final int? commentCount;
  final int? subscribedCount;

  /// 「N首 · 时长」
  final String subtitle;

  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onMore;
  final VoidCallback onShare;
  final VoidCallback onComment;
  final VoidCallback onCollect;
  final VoidCallback onDescription;
  final VoidCallback? onPlayAll;

  /// 播放全部行右侧：我喜欢的音乐=筛选，普通歌单=收藏歌单
  final VoidCallback onFilter;
  final VoidCallback onDownload;
  final VoidCallback onMultiSelect;

  /// 下拉刷新的实时位移（留白 + 越界）。下拉时整块内容被顶下去，
  /// 顶栏要反向抵消它，钉在状态栏下面不动
  final ValueListenable<double> pullDown;

  /// 顶栏高度（不含状态栏）
  static const double topBarHeight = 44;

  /// 头部信息区高度
  static const double headerHeight = 216;

  /// 播放全部区高度（含白区顶边到第一行之间的全部留白）
  static const double playAllHeight = PlaylistPlayAllBar.height;

  /// 白内容区圆角（真机实测约 8）
  static const double sheetRadius = 8;

  /// 封面边长
  static const double coverSize = 114;

  /// 封面取图档位按列表卡（150dp）算：点进来复用的就是首页/列表已缓存的那张图，
  /// 不会先灰一下再淡入
  static const double coverPresetWidth = 150;

  /// 折叠距离：白区顶边从 301.33 收起到 85.33，正好等于头部信息区高度
  static const double collapseDistance = headerHeight;

  @override
  double get minExtent => statusBarHeight + topBarHeight + playAllHeight;

  @override
  double get maxExtent => minExtent + headerHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final AppColors colors = AppTheme.colorsOf(context);
    final PlaylistColors palette = AppTheme.playlistOf(context);
    final double extent = (maxExtent - shrinkOffset).clamp(
      minExtent,
      maxExtent,
    );
    final double collapse = ((maxExtent - extent) / collapseDistance).clamp(
      0.0,
      1.0,
    );
    final double sheetTop = extent - playAllHeight;
    final double infoTop = statusBarHeight + topBarHeight;
    final double infoViewport = sheetTop > infoTop ? sheetTop - infoTop : 0;
    // 主题色是异步算的：没算出来前先用深灰兜底，避免白字压在浅色占位图上
    final Color backdrop = themeColor ?? palette.headerFallback;

    return Stack(
      // 下拉时顶栏会画到自身盒子上方（反向抵消位移），不能被 Stack 裁掉
      clipBehavior: Clip.none,
      children: <Widget>[
        // 底色：吸顶后整条都是内容区底色
        Positioned.fill(child: ColoredBox(color: palette.pageBackground)),
        // 主题色背景：随折叠线性淡出。
        // 必须比白区顶边多铺一个圆角半径：圆角缺口露出来的就是这一层，
        // 只铺到顶边的话缺口下面是页面底色，跟白区同色，圆角等于看不见
        if (collapse < 1)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: sheetTop + sheetRadius,
            child: Opacity(
              opacity: 1 - collapse,
              child: _Backdrop(
                colors: colors,
                palette: palette,
                base: backdrop,
              ),
            ),
          ),
        // 白色内容区（圆角顶边）+「播放全部」区
        Positioned(
          left: 0,
          right: 0,
          top: sheetTop,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.pageBackground,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(sheetRadius),
              ),
            ),
            child: PlaylistPlayAllBar(
              likedMusic: likedMusic,
              subtitle: subtitle,
              onPlayAll: onPlayAll,
              onPrimaryAction: likedMusic ? onFilter : onCollect,
              onDownload: onDownload,
              onMultiSelect: onMultiSelect,
            ),
          ),
        ),
        // 顶栏
        // 下拉时内容整体下移了，顶栏反向挪回去钉在状态栏下面；
        // 单独监听 pullDown，不依赖 sliver 重新 layout 的时机
        ValueListenableBuilder<double>(
          valueListenable: pullDown,
          builder: (BuildContext context, double pull, Widget? child) {
            return Positioned(
              left: 0,
              right: 0,
              top: statusBarHeight - pull.clamp(0.0, headerHeight),
              height: topBarHeight,
              child: child!,
            );
          },
          child: _TopBar(
            colors: colors,
            collapse: collapse,
            title: title,
            onBack: onBack,
            onSearch: onSearch,
            onMore: onMore,
          ),
        ),
        // 头部信息：随折叠上移并被裁掉，吸顶时完全收起
        if (infoViewport > 0 && collapse < 1)
          Positioned(
            left: 0,
            right: 0,
            top: infoTop,
            // 高度给满：滚动时用 ClipRect 裁出可见部分，不能让父级把 216 压扁
            // （压扁会让内部 Column 溢出 6.5px 报 RenderFlex overflow）
            height: headerHeight,
            child: ClipRect(
              clipper: _HeaderInfoClipper(infoViewport),
              child: Transform.translate(
                offset: Offset(0, -collapse * headerHeight),
                child: SizedBox(
                  height: headerHeight,
                  child: _HeaderInfo(
                    colors: colors,
                    palette: palette,
                    coverUrl: coverUrl,
                    likedMusic: likedMusic,
                    subscribed: subscribed,
                    title: title,
                    creatorName: creatorName,
                    creatorAvatarUrl: creatorAvatarUrl,
                    description: description,
                    playCount: playCount,
                    tag: tag,
                    shareCount: shareCount,
                    commentCount: commentCount,
                    subscribedCount: subscribedCount,
                    onShare: onShare,
                    onComment: onComment,
                    onCollect: onCollect,
                    onDescription: onDescription,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant PlaylistHeaderDelegate oldDelegate) {
    return oldDelegate.statusBarHeight != statusBarHeight ||
        oldDelegate.brightness != brightness ||
        oldDelegate.coverUrl != coverUrl ||
        oldDelegate.likedMusic != likedMusic ||
        oldDelegate.subscribed != subscribed ||
        oldDelegate.themeColor != themeColor ||
        oldDelegate.title != title ||
        oldDelegate.creatorName != creatorName ||
        oldDelegate.creatorAvatarUrl != creatorAvatarUrl ||
        oldDelegate.description != description ||
        oldDelegate.playCount != playCount ||
        oldDelegate.tag != tag ||
        oldDelegate.shareCount != shareCount ||
        oldDelegate.commentCount != commentCount ||
        oldDelegate.subscribedCount != subscribedCount ||
        oldDelegate.subtitle != subtitle;
  }
}

/// 只显示头部信息的前 [height] 像素：滚动折叠时内容上移、按可视高度裁切
class _HeaderInfoClipper extends CustomClipper<Rect> {
  const _HeaderInfoClipper(this.height);

  final double height;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, height.clamp(0.0, size.height));

  @override
  bool shouldReclip(_HeaderInfoClipper oldClipper) =>
      oldClipper.height != height;
}

/// 主题色 + 顶部略暗的垂直渐变（顶部≈底色×0.917）
class _Backdrop extends StatelessWidget {
  const _Backdrop({
    required this.colors,
    required this.palette,
    required this.base,
  });

  final AppColors colors;
  final PlaylistColors palette;
  final Color base;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<Color?>(
      // 主题色是异步算的：默认灰 → 封面主色，过渡一下别让页面「跳」一下
      // 必须用 ColorTween：Tween<Color?> 的 lerp 走 + - * 算术，Color 不支持会抛异常
      tween: ColorTween(begin: base, end: base),
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeInOut,
      builder: (BuildContext context, Color? color, Widget? child) {
        final Color current = color ?? base;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[palette.headerTopOf(current), current],
            ),
          ),
        );
      },
    );
  }
}

/// 顶栏：返回 / 搜索 / 更多；折叠后标题淡入、图标由白转深色
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.colors,
    required this.collapse,
    required this.title,
    required this.onBack,
    required this.onSearch,
    required this.onMore,
  });

  final AppColors colors;
  final double collapse;
  final String title;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final Color iconColor = Color.lerp(
      colors.onMedia,
      colors.textPrimary,
      collapse,
    )!;
    // 折叠到最后约 12% 时标题才淡入
    final double titleOpacity = ((collapse - 0.88) / 0.12).clamp(0.0, 1.0);
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Row(
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBack,
              child: SizedBox(
                width: 60,
                height: PlaylistHeaderDelegate.topBarHeight,
                child: Padding(
                  padding: const EdgeInsets.only(left: 21),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SvgPicture.asset(
                      AppConstants.playlistBackIcon,
                      width: 11,
                      height: 18,
                      fit: BoxFit.contain,
                      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
                    ),
                  ),
                ),
              ),
            ),
            const Spacer(),
            _TopIcon(
              asset: AppConstants.searchIcon,
              width: 18,
              height: 18,
              color: iconColor,
              onTap: onSearch,
            ),
            const SizedBox(width: 35),
            _TopIcon(
              asset: AppConstants.moreIcon,
              width: 6,
              height: 18,
              color: iconColor,
              onTap: onMore,
            ),
            const SizedBox(width: 23.8),
          ],
        ),
        if (titleOpacity > 0)
          // 标题左右各留 109（可用宽 188.67），超过就提前省略
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 109),
            child: Opacity(
              opacity: titleOpacity,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TopIcon extends StatelessWidget {
  const _TopIcon({
    required this.asset,
    required this.width,
    required this.height,
    required this.color,
    required this.onTap,
  });

  final String asset;
  final double width;
  final double height;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: height,
        child: SvgPicture.asset(
          asset,
          fit: BoxFit.contain,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
      ),
    );
  }
}

/// 头部信息：封面（喜欢歌单叠白心）+ 右列（标题/作者/简介）+ 三颗胶囊
class _HeaderInfo extends StatelessWidget {
  const _HeaderInfo({
    required this.colors,
    required this.palette,
    required this.coverUrl,
    required this.likedMusic,
    required this.subscribed,
    required this.title,
    required this.creatorName,
    required this.creatorAvatarUrl,
    required this.description,
    required this.playCount,
    required this.tag,
    required this.shareCount,
    required this.commentCount,
    required this.subscribedCount,
    required this.onShare,
    required this.onComment,
    required this.onCollect,
    required this.onDescription,
  });

  final AppColors colors;
  final PlaylistColors palette;
  final String coverUrl;
  final bool likedMusic;
  final bool subscribed;
  final String title;
  final String creatorName;
  final String creatorAvatarUrl;
  final String description;
  final int playCount;
  final String tag;
  final int? shareCount;
  final int? commentCount;
  final int? subscribedCount;
  final VoidCallback onShare;
  final VoidCallback onComment;
  final VoidCallback onCollect;
  final VoidCallback onDescription;

  @override
  Widget build(BuildContext context) {
    final Color primary = colors.onMedia;
    final Color secondary = colors.onMediaSecondary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: PlaylistHeaderDelegate.coverSize,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                _Cover(url: coverUrl, likedMusic: likedMusic, white: primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          height: 21.5 / 18,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _authorRow(primary: primary, secondary: secondary),
                      if (description.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        _descriptionRow(tertiary: colors.onMediaTertiary),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: <Widget>[
              Expanded(
                child: _Pill(
                  icon: AppConstants.playlistShareIcon,
                  label: '分享',
                  count: shareCount,
                  onTap: onShare,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Pill(
                  icon: AppConstants.playlistCommentIcon,
                  label: '评论',
                  count: commentCount,
                  onTap: onComment,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Pill(
                  icon: subscribed
                      ? AppConstants.playlistCollectedIcon
                      : AppConstants.playlistCollectIcon,
                  label: '收藏',
                  count: subscribedCount,
                  // 收藏数要求展示完整数字，不缩写成「万 / 亿」。
                  abbreviateCount: false,
                  // 我喜欢的音乐随账号自带，不能收藏；置灰并去掉点击响应
                  onTap: likedMusic ? null : onCollect,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _authorRow({required Color primary, required Color secondary}) {
    final String tail = likedMusic ? '${formatCount(playCount)}次播放' : tag;
    return Row(
      children: <Widget>[
        ClipOval(
          child: SizedBox(
            width: 14,
            height: 14,
            child: CoverImage(url: creatorAvatarUrl, logicalWidth: 14),
          ),
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            creatorName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, height: 17 / 13, color: secondary),
          ),
        ),
        if (tail.isNotEmpty) ...<Widget>[
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 11,
            color: AppTheme.faded(secondary, 0.2),
          ),
          const SizedBox(width: 8),
          Text(
            tail,
            style: TextStyle(fontSize: 12, height: 17 / 12, color: secondary),
          ),
        ],
      ],
    );
  }

  /// 简介行：最多两行，颜色比作者行再淡一档（不透明度约 0.38）。
  /// 箭头用 WidgetSpan 跟在最后一个字后面，不能单独放 Row 里——
  /// 那样文字换行后箭头会孤零零挂在右侧，跟正文断开
  Widget _descriptionRow({required Color tertiary}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDescription,
      child: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 12, height: 16.33 / 13, color: tertiary),
          children: <InlineSpan>[
            TextSpan(text: description),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Transform.rotate(
                  angle: math.pi,
                  child: SvgPicture.asset(
                    AppConstants.playlistBackIcon,
                    width: 7,
                    height: 11,
                    fit: BoxFit.contain,
                    colorFilter: ColorFilter.mode(tertiary, BlendMode.srcIn),
                  ),
                ),
              ),
            ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// 头部封面：114×114 圆角 8；我喜欢的音乐在中间叠白色心形
class _Cover extends StatelessWidget {
  const _Cover({
    required this.url,
    required this.likedMusic,
    required this.white,
  });

  final String url;
  final bool likedMusic;
  final Color white;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: PlaylistHeaderDelegate.coverSize,
        height: PlaylistHeaderDelegate.coverSize,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            CoverImage(
              url: url,
              logicalWidth: PlaylistHeaderDelegate.coverPresetWidth,
            ),
            if (likedMusic)
              Center(
                child: SizedBox(
                  width: 57,
                  height: 52,
                  child: CustomPaint(painter: _HeartPainter(color: white)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 心形路径（我喜欢的音乐封面中间那枚白心）
class _HeartPainter extends CustomPainter {
  const _HeartPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Path path = Path()
      ..moveTo(w * 0.5, h * 0.94)
      ..cubicTo(w * 0.12, h * 0.66, w * 0.03, h * 0.40, w * 0.05, h * 0.28)
      ..cubicTo(w * 0.08, h * 0.11, w * 0.22, h * 0.02, w * 0.34, h * 0.05)
      ..cubicTo(w * 0.42, h * 0.07, w * 0.47, h * 0.12, w * 0.5, h * 0.20)
      ..cubicTo(w * 0.53, h * 0.12, w * 0.58, h * 0.07, w * 0.66, h * 0.05)
      ..cubicTo(w * 0.78, h * 0.02, w * 0.92, h * 0.11, w * 0.95, h * 0.28)
      ..cubicTo(w * 0.97, h * 0.40, w * 0.88, h * 0.66, w * 0.5, h * 0.94)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_HeartPainter oldDelegate) => oldDelegate.color != color;
}

/// 头部一颗半透明胶囊：数字 >0 显示数字，否则显示动作名
class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
    this.abbreviateCount = true,
  });

  final String icon;
  final String label;
  final int? count;
  final VoidCallback? onTap;

  /// 为 false 时原样展示计数，不把上万 / 上亿的数字简化成单位缩写。
  final bool abbreviateCount;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final PlaylistColors palette = AppTheme.playlistOf(context);
    final int? count = this.count;
    final bool hasCount = count != null && count > 0;
    final Widget pill = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 40,
        decoration: BoxDecoration(
          color: palette.pillFill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 18,
              height: 18,
              child: SvgPicture.asset(
                icon,
                fit: BoxFit.contain,
                colorFilter: ColorFilter.mode(colors.onMedia, BlendMode.srcIn),
              ),
            ),
            const SizedBox(width: 4),
            // 完整数字位数多，再叠加系统大字体时不能挤爆胶囊：
            // 先占图标与间距外的剩余宽度，实在放不下才等比缩小。
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  hasCount
                      ? (abbreviateCount ? formatCount(count) : '$count')
                      : label,
                  // 有数字走数字字体；没数字时是「分享/评论/收藏」，
                  // 中文在 Dolphin 里是空字形，不能套。
                  // 用 w700 命中 `dolphin_bold.ttf`：常规字重在这个尺寸下偏细
                  style: hasCount
                      ? AppTheme.numeric(
                          TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: colors.onMedia,
                          ),
                        )
                      : TextStyle(fontSize: 12, color: colors.onMedia),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap != null) {
      return pill;
    }
    return Opacity(opacity: AppTheme.disabledOpacity, child: pill);
  }
}
