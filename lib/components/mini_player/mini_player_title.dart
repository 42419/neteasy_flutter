import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// 迷你播放器里的「歌名 - 歌手」。
///
/// 放不下时不省略号，按官方行为横向跑马灯。数值来自 8.2s / 60fps 录屏逐帧量测
/// （胶囊高 44dp = 222px → 5.05px/dp）：
/// - 匀速 30dp/s，全程线性，没有加减速；
/// - 每轮回开头先停 1.25s；
/// - 文本画两份、中间空 78dp：上一份的尾巴从左边出去的同时下一份的开头进来，
///   所以循环处没有跳回、没有回弹；
/// - 被窗口裁掉的一侧渐隐：右侧固定 10dp，左侧按位移从 0 长到 10dp。
///   左侧不能用「是否在滚动」这种开关——官方实测是随位移生长的，
///   一开滚就给满宽会把第一个字突然压暗，收尾回到起点时又会闪一下。
class MiniPlayerTitle extends StatelessWidget {
  const MiniPlayerTitle({super.key, required this.item, required this.colors});

  final MediaItem item;
  final AppColors colors;

  /// 滚动速度。实测 151px/s ÷ 5.05px/dp ≈ 30dp/s
  static const double speed = 30;

  /// 每轮开头的停顿。实测 3.70s 停 → 4.95s 动
  static const Duration hold = Duration(milliseconds: 1250);

  /// 两份文本之间的空白，实测 394px ≈ 78dp。
  /// 只有一段样本，分不清官方写的是固定值还是文本区宽的比例（78/224 ≈ 0.35），
  /// 这里按固定值处理，要改只动这一行。
  static const double gap = 78;

  /// 裁切边的渐隐宽度，实测 48px ≈ 9.5dp
  static const double fade = 10;

  /// 语义和换歌判定用：两段文字拼起来的完整标题
  String get plainText {
    final String artist = item.artist ?? '';
    return artist.isEmpty ? item.title : '${item.title} - $artist';
  }

  /// 歌名与歌手同字号，只靠字重和颜色区分（截图里两段字高是一样的）。
  ///
  /// 根 span 显式带 `DefaultTextStyle`：`RichText` 不像 `Text` 那样自己合并默认样式，
  /// 而测量和绘制必须用同一个 span，否则量出来的宽度和画出来的对不上，
  /// 会在「差几个像素」的位置反复切进切出跑马灯。
  InlineSpan _span(BuildContext context) {
    final String artist = item.artist ?? '';
    return TextSpan(
      style: DefaultTextStyle.of(context).style,
      children: <InlineSpan>[
        TextSpan(
          text: item.title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: colors.textPrimary,
          ),
        ),
        if (artist.isNotEmpty)
          TextSpan(
            text: ' - $artist',
            style: TextStyle(fontSize: 14, color: colors.textSecondary),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final InlineSpan span = _span(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double viewport = constraints.maxWidth;
        final double textWidth = _measure(span, scaler);
        // 放得下、或系统要求减少动效：保持一行文本。后者退化成省略号，
        // 跑马灯对关闭动画的用户来说就是「文字一直在动」，比截断更糟
        if (!viewport.isFinite ||
            textWidth <= viewport ||
            MediaQuery.disableAnimationsOf(context)) {
          return RichText(
            text: span,
            textScaler: scaler,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
          );
        }
        return _Marquee(
          span: span,
          text: plainText,
          textWidth: textWidth,
          scaler: scaler,
          tint: colors.textPrimary,
        );
      },
    );
  }

  static double _measure(InlineSpan span, TextScaler scaler) {
    final TextPainter painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  /// 左边缘渐隐的宽度（dp）。官方是**跟着位移长出来的**，不是一开滚就满宽：
  /// 逐帧量下来 10px → 20px → 38px → 54px，约 0.3s 后停在 10dp 左右。
  ///
  /// 所以起步那一帧宽度是 0，第一个字不会被突然压暗；头部滚出满宽之后才固定。
  /// 第一份尾巴出完（shift ≥ 文本宽）或循环回到起点时同样是 0——
  /// 那两处左边没有字被裁，再给遮罩就会在回到起点的一瞬间闪一下。
  static double leftFadeWidth(double shift, double textWidth) {
    if (shift <= 0 || shift >= textWidth) {
      return 0;
    }
    return shift < fade ? shift : fade;
  }
}

/// 溢出后的跑马灯本体。宽高沿用父级的约束，文字按 sy 平移。
class _Marquee extends StatefulWidget {
  const _Marquee({
    required this.span,
    required this.text,
    required this.textWidth,
    required this.scaler,
    required this.tint,
  });

  final InlineSpan span;
  final String text;
  final double textWidth;
  final TextScaler scaler;

  /// 遮罩色：`dstIn` 只吃 alpha，颜色本身不参与绘制
  final Color tint;

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late Animation<double> _progress;

  double get _distance => widget.textWidth + MiniPlayerTitle.gap;

  /// 一轮 = 停顿 + 匀速走完「文本宽 + 间隔」。
  /// 用权重拼，不用 Curve：停顿时值恒为 0，之后严格线性。
  Animation<double> _buildProgress() {
    final int holdMs = MiniPlayerTitle.hold.inMilliseconds;
    final int scrollMs = (_distance / MiniPlayerTitle.speed * 1000)
        .round()
        .clamp(1, 1 << 20);
    _controller.duration = Duration(milliseconds: holdMs + scrollMs);
    final TweenSequence<double> sequence = TweenSequence<double>(
      <TweenSequenceItem<double>>[
        TweenSequenceItem<double>(
          tween: ConstantTween<double>(0),
          weight: holdMs.toDouble(),
        ),
        TweenSequenceItem<double>(
          tween: Tween<double>(begin: 0, end: 1),
          weight: scrollMs.toDouble(),
        ),
      ],
    );
    return _controller.drive(sequence);
  }

  /// 换歌、字号变化：复位到开头，重新走一遍「先停后滚」
  void _restart() {
    _progress = _buildProgress();
    _controller
      ..stop()
      ..value = 0
      ..repeat();
  }

  @override
  void initState() {
    super.initState();
    // 先建进度（顺带把 duration 设好），否则 repeat() 没有周期会断言失败
    _progress = _buildProgress();
    _controller.repeat();
  }

  @override
  void didUpdateWidget(_Marquee oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text ||
        widget.textWidth != oldWidget.textWidth) {
      _restart();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 右边缘始终被裁（文本比窗口宽），所以那一侧固定满宽；
  /// 左侧按 [MiniPlayerTitle.leftFadeWidth] 随位移生长
  Shader _mask(Rect bounds, {required double leftFadeWidth}) {
    final double width = bounds.width <= 0 ? 1 : bounds.width;
    final double rightEdge = (MiniPlayerTitle.fade / width).clamp(0.0, 0.5);
    final double leftEdge = (leftFadeWidth / width).clamp(0.0, 0.5);
    final Color on = widget.tint;
    final Color off = AppTheme.faded(widget.tint, AppTheme.alphaHidden);
    if (leftEdge <= 0) {
      return LinearGradient(
        colors: <Color>[on, on, off],
        stops: <double>[0, 1 - rightEdge, 1],
      ).createShader(bounds);
    }
    return LinearGradient(
      colors: <Color>[off, on, on, off],
      stops: <double>[0, leftEdge, 1 - rightEdge, 1],
    ).createShader(bounds);
  }

  Widget _text() {
    return RichText(
      text: widget.span,
      textScaler: widget.scaler,
      maxLines: 1,
      textDirection: TextDirection.ltr,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? _) {
              final double shift = _distance * _progress.value;
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (Rect bounds) => _mask(
                  bounds,
                  leftFadeWidth: MiniPlayerTitle.leftFadeWidth(
                    shift,
                    widget.textWidth,
                  ),
                ),
                // OverflowBox：第二份文本让内容比窗口宽，直接放进 Row 会报溢出
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  maxWidth: double.infinity,
                  child: Transform.translate(
                    offset: Offset(-shift, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _text(),
                        const SizedBox(width: MiniPlayerTitle.gap),
                        _text(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
