import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../theme/app_theme.dart';

/// 网易云式的下拉刷新。
///
/// 和 Material 的 `RefreshIndicator` 不一样：内容是跟着手指一块往下走的，
/// 拉出来的空档里放启动页那个音符描边动画——只不过启动页是自动播，
/// 这里是「跟手」播，描边的生长进度直接由下拉距离决定，松手才自己续上。
///
/// 用法：`builder` 拿到 [extraTop]，把它垫在第一个 sliver 顶上。
/// 刷新悬停期间靠这段空白把内容撑在拉下来的位置，指示器才有地方待着；
/// 否则松手后回弹会把内容收回去，指示器就压在头像上了。
///
/// 外层的滚动视图要用 [BouncingScrollPhysics]：只有允许越界，`pixels`
/// 才会变成负数，才量得到下拉距离，内容也才会真的跟着走。
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.builder,
    this.threshold = 90,
    this.extraTop,
    this.indicatorColor,
    this.indicatorTop = 0,
    this.pullValue,
  });

  /// 松手后要等的事；它返回的 Future 一完成就收起来
  final Future<void> Function() onRefresh;

  /// [extraTop] 是刷新悬停时内容顶部要多垫的空白
  final Widget Function(BuildContext context, double extraTop) builder;

  /// 拉过这个距离松手就刷新，也是描边长满的位置
  final double threshold;

  /// 想让别处（比如固定在滚动视图后面的头部背景）跟着刷新留白一起动时传进来，
  /// 值和 `builder` 拿到的 `extraTop` 同步。不传就内部自己管；
  /// 传了由调用方负责 dispose，生命周期内不要换对象。
  final ValueNotifier<double>? extraTop;

  /// 音符描边和圆底的颜色。不传就跟随正文色：浅色主题近黑、深色主题近白。
  ///
  /// 页面底色不是白 / 近黑时要传死值。「我的」页的指示器压在头像模糊出来的
  /// 深色头部上，浅色主题那圈近黑描边在里面几乎看不见，所以那里固定用白色。
  final Color? indicatorColor;

  /// 指示器距页面顶部的固定偏移（dp）。歌单详情要把它放到顶栏下面，
  /// 传状态栏 + 顶栏高度；默认 0 仍是原来的最顶上
  final double indicatorTop;

  /// 视觉位移（留白 + 越界）的实时值，给需要跟着下拉固定的顶栏用。
  /// 传了由调用方负责 dispose
  final ValueNotifier<double>? pullValue;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh>
    with TickerProviderStateMixin {
  /// 指示器只跟着一小部分手指位移走：内容走满格、指示器只挪一点，
  /// 拉得越远两者离得越开，看起来才有「重心落在后面」的手感
  static const double _damping = 0.1;

  /// 圆形底直径
  static const double _size = 50;

  /// 动画画布是 132×132，但那条描边只占画布的 44%×49%（导出时自带留白），
  /// 所以画布要和圆底一样大——画布给小了，描边就只剩一小坨。
  static const double _noteBox = _size;

  /// 拉过这个距离指示器才开始露头，之前完全不出现。
  /// 和 `threshold` 是同一把尺子（下拉距离），注意不要取到比 threshold 还大
  static const double _appearAt = 28;

  /// 描边在第 42 帧长满（整段 78 帧），之后是呼吸。
  /// 跟手阶段只走到这里，剩下的留给刷新中循环。
  static const double _growth = 42 / 78;

  /// 松手后收回用的时长。
  ///
  /// 不要依赖物理回弹：`BouncingScrollPhysics` 在「零速度松手 + 越界」时走的是
  /// 一条半衰期 70ms 的指数衰减，80ms 就冲过大半，等到被留白接住那一刻
  /// 速度还有八九百 px/s，等于硬生生截停。所以可见位置不听物理的，
  /// 按这条曲线自己走，起止速度都是 0。
  static const Duration _settleDuration = Duration(milliseconds: 340);

  late final AnimationController _scrub = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// 松手后「收回到位」的进度：0 → 1
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: _settleDuration,
  );

  /// 内容顶部的留白（dp）。它和物理回弹互为补偿，差额由 [_targetOffset] 决定
  late final ValueNotifier<double> _pad =
      widget.extraTop ?? ValueNotifier<double>(0);

  /// 内容的视觉位移（被顶下去多少 dp），指示器跟它走
  final ValueNotifier<double> _pull = ValueNotifier<double>(0);

  /// 手指还按在屏幕上
  bool _dragging = false;

  /// 当前下拉距离是否来自 NestedScrollView 内层的 OverscrollNotification；
  /// 这种模式下内层 pixels 始终是 0，不能用它来清零/计算 _over。
  bool _nestedPull = false;

  /// 这一轮手势已经判过松手了，不要重复触发
  bool _decided = false;

  bool _refreshing = false;

  /// 这一轮手势里最后一帧手指拉的位移；松手后像素会立刻回弹，
  /// 判定要用松手前的值，不能用回弹后的
  double _lastDragPull = 0;

  /// 最近一次滚动通知里的越界距离（>= 0）
  double _over = 0;

  /// 最近一次的视觉位移（留白 + 越界），收回曲线的起点要取它。
  /// 不要在松手那一帧现算：那时物理已经先跑掉几十像素，起点会丢失一截，
  /// 表现为松手瞬间内容先蹦一下
  double _visual = 0;

  /// 收回的起点 / 终点（dp）
  double _landFrom = 0;
  double _landTo = 0;

  @override
  void initState() {
    super.initState();
    _settle.addListener(_syncOffset);
  }

  @override
  void dispose() {
    _settle.dispose();
    _scrub.dispose();
    // 外面传进来的由外面释放
    if (widget.extraTop == null) {
      _pad.dispose();
    }
    _pull.dispose();
    super.dispose();
  }

  /// 内容现在该被顶下去多少（dp）。
  ///
  /// 手指拉着时就是越界距离，一比一跟手；松手之后交给 [_settle] 的曲线，
  /// 从松手那一格走到悬停位（或者归零）。
  double get _targetOffset {
    if (_dragging) {
      return _over;
    }
    final double t = Curves.easeInOutCubic.transform(_settle.value);
    return _landFrom + (_landTo - _landFrom) * t;
  }

  /// 把「想让它停在哪」换算成留白：滚动位置已经越界了，留白只补差额，
  /// 加起来正好落在曲线上。
  ///
  /// 留白不能是负的（没法把内容往上拽），所以这条曲线只能比物理回弹走得慢
  /// 或一样快——物理回弹本来就快，正常情况下一直是留白在主导。
  void _syncOffset() {
    final double target = _targetOffset;
    final double pad;
    final double visual;
    if (_nestedPull) {
      // NestedScrollView 的内层被 clamp 住，没有负 pixels 可跟手；
      // 直接把累计的嵌套越界当成留白把内容撑下去，视觉位移才跟手指一致。
      pad = target;
      visual = target;
    } else {
      pad = (target - _over).clamp(0.0, double.infinity);
      visual = pad + _over;
    }
    _pad.value = pad;
    _visual = visual;
    _pull.value = _visual;
    widget.pullValue?.value = _visual;
    // 刷新中描边自己在呼吸，不要被这里覆盖
    if (!_refreshing) {
      _scrub.value = (_visual / widget.threshold).clamp(0.0, 1.0) * _growth;
    }
  }

  bool _onScroll(ScrollNotification notification) {
    // 横向翻页、横向列表的滚动不参与下拉。
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification.depth != 0) {
      return _onNestedScroll(notification);
    }
    // 本组件自己的滚动视图；嵌套下拉期间它的 pixels 恒为 0，不能覆盖刚累计的 _over。
    if (!_nestedPull) {
      _over = notification.metrics.pixels < 0
          ? -notification.metrics.pixels
          : 0;
    }

    if (notification is ScrollUpdateNotification) {
      if (notification.dragDetails != null) {
        // 手指在拉：一比一跟手
        _dragging = true;
        // 只要还有拖拽帧就说明手指没松，上一轮的判定作废
        _decided = false;
        if (_nestedPull) {
          // 嵌套下拉后又拖着外层往上走（回拉），这次下拉作废，
          // 否则 _lastDragPull 会停在旧的最大拉距，松手误触发刷新。
          _nestedPull = false;
          _over = 0;
        }
        _lastDragPull = _over;
        _syncOffset();
      } else if (_dragging) {
        // 松手后的第一帧：先判要不要刷新，之后交给曲线
        _release();
      } else {
        // 曲线在走、物理也在回弹，逐帧重算留白
        _syncOffset();
      }
    } else if (notification is ScrollEndNotification && _dragging) {
      _release();
    }
    return false;
  }

  /// NestedScrollView 的内层列表（clamping）被顶住时 pixels 还是 0，只抛
  /// [OverscrollNotification]；把负向 over 累计成下拉距离，松手仍由外层
  /// [ScrollEndNotification] 走 _release。其他深度 >0 的纵向列表通知不参与。
  bool _onNestedScroll(ScrollNotification notification) {
    if (notification is OverscrollNotification) {
      if (notification.dragDetails != null && notification.overscroll < 0) {
        _nestedPull = true;
        _dragging = true;
        _decided = false;
        _over += -notification.overscroll;
        _lastDragPull = _over;
        _syncOffset();
      } else if (_nestedPull) {
        // 回拉越过原位后改成内层正常滚动，之前的拉距不能再拿来刷新。
        _over = 0;
        _nestedPull = false;
        _lastDragPull = 0;
        _syncOffset();
      }
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        _nestedPull) {
      _over = 0;
      _nestedPull = false;
      _lastDragPull = 0;
      _syncOffset();
    }
    return false;
  }

  void _release() {
    _dragging = false;
    if (_decided) {
      return;
    }
    _decided = true;
    if (_nestedPull) {
      // 内层 pixels 不会回弹；把它交回给留白曲线，从当前视觉位置收拢。
      _nestedPull = false;
      _over = 0;
    }
    if (_lastDragPull >= widget.threshold) {
      _startRefresh();
    } else {
      // 没拉够：从当前位置收回零位
      _settleTo(0);
    }
  }

  /// 从当前视觉位置走一条曲线到 [to]
  void _settleTo(double to) {
    _landFrom = _visual;
    _landTo = to;
    _settle.forward(from: 0);
    _syncOffset();
  }

  void _startRefresh() {
    if (_refreshing) {
      return;
    }
    _refreshing = true;
    _scrub.value = _growth;
    // 刷新中来回呼吸第 42–78 帧，和启动页停下来之后那段是同一段
    _scrub.repeat(
      min: _growth,
      max: 1,
      reverse: true,
      period: const Duration(milliseconds: 900),
    );
    _settleTo(widget.threshold);
    _runRefresh();
  }

  Future<void> _runRefresh() async {
    try {
      await widget.onRefresh();
    } catch (error) {
      // 回调抛异常也必须收起刷新态，并避免把异常漏成未处理的异步错误
      debugPrint('下拉刷新失败：$error');
    } finally {
      if (mounted) {
        _refreshing = false;
        _scrub.stop();
        // 描边跟着内容一起收：_syncOffset 每帧按视觉位置重算
        _settleTo(0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: <Widget>[
          // 只有留白真的变了才重建内容；跟手阶段留白恒为 0，不牵连滚动视图
          AnimatedBuilder(
            animation: _pad,
            builder: (BuildContext context, Widget? child) =>
                widget.builder(context, _pad.value),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _pull,
                // 圆底和音符只在主题变化时重建，不跟着每一帧下拉走
                child: _buildIndicator(colors),
                builder: (BuildContext context, Widget? child) {
                  final double shown = _pull.value;
                  final double span = widget.threshold - _appearAt;
                  final double t = span <= 0
                      ? 1.0
                      : ((shown - _appearAt) / span).clamp(0.0, 1.0);
                  if (t == 0) {
                    return const SizedBox.shrink();
                  }
                  return Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top:
                            widget.indicatorTop +
                            shown.clamp(0, widget.threshold) * _damping,
                      ),
                      child: Opacity(opacity: t, child: child),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 浅色圆底 + 中间的网易云音符
  Widget _buildIndicator(AppColors colors) {
    final Color tint = widget.indicatorColor ?? colors.textPrimary;
    return SizedBox(
      width: _size,
      height: _size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppTheme.faded(tint, AppTheme.alphaTint),
        ),
        child: ClipOval(
          child: ColorFiltered(
            // 动画里只有一条纯黑描边，深色底必须整体换色，否则等于隐形
            colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
            child: Lottie.asset(
              AppConstants.loadingAnimation,
              controller: _scrub,
              width: _noteBox,
              height: _noteBox,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
