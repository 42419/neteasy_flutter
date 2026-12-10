import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';

/// 「搜索历史」：标题 + 垃圾桶，下面是胶囊形的历史词。
///
/// 一行放得下就直接铺开；放不下时默认只显示**第一行**，右端压一个渐隐 + 下箭头，
/// 点开展开全部，再点收起。
class SearchHistorySection extends StatefulWidget {
  const SearchHistorySection({
    super.key,
    required this.items,
    required this.onTapItem,
    required this.onClear,
  });

  final List<String> items;
  final ValueChanged<String> onTapItem;

  /// 点垃圾桶（由外面弹确认框）
  final VoidCallback onClear;

  @override
  State<SearchHistorySection> createState() => _SearchHistorySectionState();
}

class _SearchHistorySectionState extends State<SearchHistorySection> {
  bool _expanded = false;

  static const double _chipHeight = 32;
  static const double _gap = 8;
  static const double _chipPadding = 14;
  static const TextStyle _chipTextStyle = TextStyle(fontSize: 14, height: 1.2);

  /// 所有词排成一行放不放得下（用文字实际宽度估算，不是按个数）。
  bool _fitsOneRow(double maxWidth, TextScaler scaler) {
    double total = 0;
    for (int i = 0; i < widget.items.length; i++) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: widget.items[i], style: _chipTextStyle),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      // 左右内边距 + 描边各 1
      total += painter.width + _chipPadding * 2 + 2;
      painter.dispose();
      if (i > 0) {
        total += _gap;
      }
      if (total > maxWidth) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
          child: Row(
            children: <Widget>[
              Text(
                '搜索历史',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onClear,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SvgPicture.asset(
                    AppConstants.searchClearIcon,
                    width: 16,
                    height: 16,
                    colorFilter: ColorFilter.mode(
                      colors.textTertiary,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double width = constraints.maxWidth;
              final bool overflow = !_fitsOneRow(width, scaler);
              final Widget chips = Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: <Widget>[
                  for (final String item in widget.items)
                    _Chip(
                      text: item,
                      maxWidth: width,
                      colors: colors,
                      onTap: () => widget.onTapItem(item),
                    ),
                ],
              );
              if (!overflow) {
                return chips;
              }
              if (_expanded) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Align(alignment: Alignment.centerLeft, child: chips),
                    const SizedBox(height: 6),
                    _ChevronButton(
                      up: true,
                      colors: colors,
                      onTap: () => setState(() => _expanded = false),
                    ),
                  ],
                );
              }
              // 折叠：只露第一行，其余裁掉；右端压渐隐 + 下箭头
              return SizedBox(
                height: _chipHeight,
                child: Stack(
                  children: <Widget>[
                    // 1. 底层：渲染所有标签，并使用 ShaderMask 做平滑渐隐
                    Positioned.fill(
                      child: ShaderMask(
                        shaderCallback: (Rect bounds) {
                          return const LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: <Color>[
                              AppTheme.maskOpaque, // 完全不透明
                              AppTheme.maskOpaque, // 渐变开始前保持完全不透明
                              AppTheme.transparent, // 完全透明
                            ],
                            stops: <double>[0.0, 0.7, 0.9],
                          ).createShader(bounds);
                        },
                        blendMode: BlendMode.dstIn,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: chips,
                          ),
                        ),
                      ),
                    ),

                    // 2. 顶层：固定的展开按钮，不受渐隐影响
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _ChevronButton(
                          up: false,
                          colors: colors,
                          onTap: () => setState(() => _expanded = true),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.text,
    required this.maxWidth,
    required this.colors,
    required this.onTap,
  });

  final String text;
  final double maxWidth;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: _SearchHistorySectionState._chipPadding,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.divider, width: 1),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _SearchHistorySectionState._chipTextStyle.copyWith(
              color: colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChevronButton extends StatelessWidget {
  const _ChevronButton({
    required this.up,
    required this.colors,
    required this.onTap,
  });

  final bool up;
  final AppColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: colors.background,
          shape: BoxShape.circle,
          border: Border.all(color: colors.divider, width: 1),
        ),
        child: Icon(
          up
              ? Icons.keyboard_arrow_up_rounded
              : Icons.keyboard_arrow_down_rounded,
          size: 20,
          color: colors.textTertiary,
        ),
      ),
    );
  }
}
