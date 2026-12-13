import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 实心红圆 + 白色播放三角，「播放全部」那一行的按钮。
///
/// 每日推荐（20dp）、搜索结果（23dp）、歌单详情（约 36dp）尺寸各不相同，
/// 所以尺寸由调用方给；圆和三角的比例固定，不要再各写一份 Container。
class BrandPlayButton extends StatelessWidget {
  const BrandPlayButton({super.key, this.size = 20});

  /// 圆的直径；白三角按它的 0.65 缩放
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppTheme.brand,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.play_arrow_rounded,
        size: size * 0.65,
        color: AppTheme.colorsOf(context).onMedia,
      ),
    );
  }
}
