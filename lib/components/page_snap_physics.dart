import 'package:material_ui/material_ui.dart';

/// 按**固定页宽**整页吸附的滚动物理效果：拖过半页或甩一下就翻页，否则回弹。
///
/// 逻辑照搬 Flutter 的 `PageScrollPhysics`，区别只在页宽：`PageScrollPhysics`
/// 用视口宽度当页宽，这里用 [pageExtent] 给的页宽——我们的一页比屏幕窄，
/// 好让下一页露出一小截提示可以滑。
///
/// 配合 `ListView(itemExtent: 页宽)` 使用，并在列表右侧补「屏宽 − 页宽」的空白，
/// 最后一页才能和前面的页一样吸附到屏幕左边（`PageView` 做不到这一点）。
class PageSnapPhysics extends ScrollPhysics {
  const PageSnapPhysics({required this.pageExtent, super.parent});

  /// 当前页宽。用函数而不是数值：物理效果实例会被滚动位置长期持有，
  /// 页宽变了（折叠屏展开、分屏）得能读到最新的。
  final double Function() pageExtent;

  @override
  PageSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return PageSnapPhysics(
      pageExtent: pageExtent,
      parent: buildParent(ancestor),
    );
  }

  double _targetPixels(
    ScrollMetrics position,
    Tolerance tolerance,
    double velocity,
    double extent,
  ) {
    double page = position.pixels / extent;
    if (velocity < -tolerance.velocity) {
      page -= 0.5;
    } else if (velocity > tolerance.velocity) {
      page += 0.5;
    }
    return (page.roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final double extent = pageExtent();
    // 越界且没在往回走：交给父类的回弹；页宽还没量出来也走父类
    if (extent <= 0 ||
        (velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final Tolerance tolerance = toleranceFor(position);
    final double target = _targetPixels(position, tolerance, velocity, extent);
    if (target != position.pixels) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        target,
        velocity,
        tolerance: tolerance,
      );
    }
    return null;
  }

  @override
  bool get allowImplicitScrolling => false;
}
