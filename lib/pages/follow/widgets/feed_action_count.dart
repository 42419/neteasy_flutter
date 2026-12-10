import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../utils/format.dart';

/// 图标 + 计数的互动数（点赞 / 评论 / 分享）。
///
/// 动态详情底栏（20·13·primary）、大图页底部（24·15·onMedia）、
/// 评论行的点赞（16·12·secondary）原来是三份几乎相同的实现，只有
/// 尺寸与颜色不同，这里参数化收成一份。
///
/// 注意：动态列表卡片里的那份用的是 `OverflowBox` 光学对齐（留白大的图标要
/// 按比例放大再塞回 16dp 占位），结构不同，没收进来。
class FeedActionCount extends StatelessWidget {
  const FeedActionCount({
    super.key,
    required this.asset,
    required this.count,
    required this.color,
    this.iconSize = 20,
    this.gap = 5,
    this.fontSize = 13,
    this.tinted = true,
    this.onTap,
  });

  final String asset;
  final int count;

  /// 数字颜色；图标单色时也用它染色
  final Color color;

  final double iconSize;
  final double gap;
  final double fontSize;

  /// 自带配色的图标（已点赞的红心）传 false，不要再染一次
  final bool tinted;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SvgPicture.asset(
          asset,
          width: iconSize,
          height: iconSize,
          colorFilter: tinted ? ColorFilter.mode(color, BlendMode.srcIn) : null,
        ),
        SizedBox(width: gap),
        Text(
          formatCount(count),
          // 数字等宽：9 变 10 时后面的内容不会跟着挪
          style: AppTheme.numeric(
            TextStyle(fontSize: fontSize, height: 1.2, color: color),
          ),
        ),
      ],
    );
    if (onTap == null) {
      return content;
    }
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}
