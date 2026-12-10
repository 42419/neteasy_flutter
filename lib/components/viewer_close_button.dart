import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../theme/app_theme.dart';

/// 全屏层（动态详情、大图页）左上角的关闭按钮：白色 X。
///
/// 点击面积给到 48×48（图标只有 16），因为这两个页面都是"整屏压暗"的模态层，
/// 手指落点本来就偏，按图标大小做命中区会很难点中。
class ViewerCloseButton extends StatelessWidget {
  const ViewerCloseButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Semantics(
      button: true,
      label: '关闭',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: SvgPicture.asset(
              AppConstants.viewerCloseIcon,
              width: 16,
              height: 16,
              colorFilter: ColorFilter.mode(colors.onMedia, BlendMode.srcIn),
            ),
          ),
        ),
      ),
    );
  }
}
