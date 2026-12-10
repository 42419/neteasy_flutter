import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../theme/app_theme.dart';

/// 圆头像：空 URL 时画灰底占位，避免列表里出现空洞。
class FeedAvatar extends StatelessWidget {
  const FeedAvatar({super.key, required this.url, this.size = 40});

  final String url;

  /// 直径；关注流用 40，评论行 32 之类的地方可以直接传
  final double size;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: url.isEmpty
            ? ColoredBox(color: colors.placeholder)
            : CoverImage(url: url, logicalWidth: size),
      ),
    );
  }
}
