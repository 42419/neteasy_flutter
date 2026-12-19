import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../../stores/player_store.dart';
import '../../theme/app_theme.dart';

/// 播放 / 暂停键：外圈是播放进度，取地址或缓冲时换成转圈。
///
/// 进度环以前订阅 `AudioService.position`；该静态流的 `onCancel` 不会取消
/// 插件内部按 5Hz（最短 16ms）建的常驻 Timer，暂停/退订后仍会唤醒。
/// 这里改为读取 [PlayerStore] 最近一次 PlaybackState 的外推位置，仅在
/// 「在播放且未缓冲」时由 Ticker 逐帧刷新；暂停即停，Ticker 随帧调度在后台
/// 也不会出帧。
class MiniPlayerPlayButton extends StatefulWidget {
  const MiniPlayerPlayButton({
    super.key,
    required this.player,
    required this.item,
    required this.colors,
  });

  final PlayerStore player;
  final MediaItem item;
  final AppColors colors;

  /// 进度环直径与线宽（截图 70px / 5px）
  static const double _ringSize = 24;
  static const double _stroke = 1.8;

  @override
  State<MiniPlayerPlayButton> createState() => _MiniPlayerPlayButtonState();
}

class _MiniPlayerPlayButtonState extends State<MiniPlayerPlayButton>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  int get _totalMs => widget.item.duration?.inMilliseconds ?? 0;

  bool get _shouldTick =>
      widget.player.playing && !widget.player.loading && _totalMs > 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.player.addListener(_onPlayerChanged);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant MiniPlayerPlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      oldWidget.player.removeListener(_onPlayerChanged);
      widget.player.addListener(_onPlayerChanged);
    }
    _syncTicker();
  }

  void _onTick(Duration _) {
    if (mounted) {
      setState(() {});
    }
  }

  void _onPlayerChanged() {
    if (!mounted) {
      return;
    }
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    if (_shouldTick) {
      if (!_ticker.isActive) {
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayerChanged);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PlayerStore player = widget.player;
    final AppColors colors = widget.colors;
    final int totalMs = _totalMs;
    final int posMs = player.position.inMilliseconds;
    final double progress = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: player.toggle,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          // Ticker 每帧改进度会让 CustomPaint 触发重绘；不隔离的话最近的重绘边界
          // 是整页路由，播放时会把底栏和其他内容一起重录。只把 24dp 进度环隔开。
          child: RepaintBoundary(
            child: SizedBox(
              width: MiniPlayerPlayButton._ringSize,
              height: MiniPlayerPlayButton._ringSize,
              child: player.loading
                  // 不传 value：不定进度的转圈
                  ? Padding(
                      padding: const EdgeInsets.all(3),
                      child: CircularProgressIndicator(
                        strokeWidth: MiniPlayerPlayButton._stroke,
                        color: colors.textPrimary,
                      ),
                    )
                  : CustomPaint(
                      painter: MiniPlayerRingPainter(
                        progress: progress,
                        track: colors.progressTrack,
                        color: colors.textPrimary,
                        stroke: MiniPlayerPlayButton._stroke,
                      ),
                      child: Center(
                        child: Icon(
                          player.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 16,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 播放进度环：灰色底槽 + 从 12 点顺时针的进度弧。
///
/// 进度为 0 时只剩一个圆头小点，弧形画不出来，单独补一个。
class MiniPlayerRingPainter extends CustomPainter {
  const MiniPlayerRingPainter({
    required this.progress,
    required this.track,
    required this.color,
    required this.stroke,
  });

  final double progress;
  final Color track;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = (size.shortestSide - stroke) / 2;
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawCircle(center, radius, paint);

    if (progress < 0.01) {
      canvas.drawCircle(
        Offset(center.dx, center.dy - radius),
        stroke / 2,
        Paint()..color = color,
      );
      return;
    }
    paint.color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(MiniPlayerRingPainter old) =>
      old.progress != progress || old.track != track || old.color != color;
}
