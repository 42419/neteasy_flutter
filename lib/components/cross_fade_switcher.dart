import 'package:material_ui/material_ui.dart';

/// 骨架与真实内容之间的交叉淡入淡出。
///
/// 过渡期间新旧两棵内容树会同时挂载在 [Stack] 里（旧内容在下、新内容在上），
/// 所以调用方要保证两者不共用同一个 ScrollController / overlap handle。
/// 用自管的一个 controller 同时驱动两边：旧内容 1→0、新内容 0→1，
/// easeOut 互补保证两层透明度之和始终约为 1，重叠的静态部分不会透出底色。
/// 内容跑满后立刻卸掉旧树，避免骨架的扫光动画继续空转。
/// 系统开启减少动态效果时直接显示新内容，不播过渡。
class CrossFadeSwitcher extends StatefulWidget {
  const CrossFadeSwitcher({
    super.key,
    required this.child,
    this.duration = defaultDuration,
  });

  /// 骨架 → 真实内容的默认过渡时长；头部背景头像的淡入也按这个时长走，
  /// 两层同时开始、同时结束。
  static const Duration defaultDuration = Duration(milliseconds: 320);

  final Widget child;
  final Duration duration;

  @override
  State<CrossFadeSwitcher> createState() => _CrossFadeSwitcherState();
}

class _CrossFadeSwitcherState extends State<CrossFadeSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..addStatusListener(_onStatus);

  /// 当前在上层、即将成为唯一内容的那棵
  late Widget _current = widget.child;

  /// 每段内容的稳定 key，跟着内容生命周期走，不跟着「incoming / outgoing」角色走。
  /// 如果按角色命名 key，换层时旧 incoming 的 element 会被配给新 incoming，
  /// 正在淡出的子树整棵重建（滚动位置、扫光等 State 全丢）。
  int _nextGeneration = 0;
  late Key _currentKey = ValueKey<int>(_nextGeneration++);
  Key? _outgoingKey;

  /// 正在淡出的旧内容；为空表示不在过渡中
  Widget? _outgoing;

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce =
        (MediaQuery.maybeReduceMotionOf(context) ?? false) ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (reduce == _reduceMotion) {
      return;
    }
    _reduceMotion = reduce;
    if (reduce) {
      // 过渡途中打开减少动态效果：立刻落到最终内容，别停在半透明。
      _controller.stop();
      _outgoing = null;
      _outgoingKey = null;
      _current = widget.child;
    }
  }

  @override
  void didUpdateWidget(covariant CrossFadeSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (_reduceMotion) {
      _current = widget.child;
      _outgoing = null;
      _outgoingKey = null;
      return;
    }
    if (Widget.canUpdate(_current, widget.child)) {
      // 同一形态的数据刷新（例如列表追加）：原地更新，不重播过渡。
      _current = widget.child;
      return;
    }
    _outgoing = _current;
    _outgoingKey = _currentKey;
    _currentKey = ValueKey<int>(_nextGeneration++);
    _current = widget.child;
    _controller.forward(from: 0);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoing != null && mounted) {
      setState(() {
        _outgoing = null;
        _outgoingKey = null;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final Widget? outgoing = _reduceMotion ? null : _outgoing;
        final double t = _reduceMotion
            ? 1
            : Curves.easeOut.transform(_controller.value);
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (outgoing != null)
              _layer(
                key: _outgoingKey!,
                opacity: 1 - t,
                inert: true,
                child: outgoing,
              ),
            _layer(
              key: _currentKey,
              opacity: outgoing == null ? 1 : t,
              inert: false,
              child: _current,
            ),
          ],
        );
      },
    );
  }

  /// 两层包同样结构的壳，只切 `inert` 布尔值：如果按角色决定要不要套
  /// IgnorePointer，旧层从「无」变「有」也会换掉子树根类型、一样丢 State。
  /// 旧层淡出时同时屏蔽指针、读屏与焦点，焦点不会落到两份内容上。
  Widget _layer({
    required Key key,
    required Widget child,
    required double opacity,
    required bool inert,
  }) {
    return Opacity(
      key: key,
      opacity: opacity,
      child: IgnorePointer(
        ignoring: inert,
        child: ExcludeSemantics(
          excluding: inert,
          child: ExcludeFocus(
            excluding: inert,
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
  }
}
