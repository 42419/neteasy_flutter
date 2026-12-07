import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';

/// 「新建歌单」「导入外部歌单」两行 + 底部说明。
///
/// 左边都是 48dp 的方块按钮，标题 15sp，导入那行多一句灰色副标题。
/// 两个入口都还没接弹窗，先只有视觉。
class ProfileActionRows extends StatelessWidget {
  const ProfileActionRows({super.key});

  /// 两行 68dp + 底部说明约 44dp；PageView 计算页高时用。
  static const double height = AppTheme.listRowHeight * 2 + 44;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final ProfileColors profileColors = AppTheme.profileOf(context);
    return Column(
      children: <Widget>[
        _ActionRow(
          asset: AppConstants.addIcon,
          title: '新建歌单',
          colors: colors,
          background: profileColors.mutedCard,
        ),
        _ActionRow(
          asset: AppConstants.profileImportIcon,
          title: '导入外部歌单',
          subtitle: '轻松导入其他 APP 里的歌单',
          colors: colors,
          background: profileColors.mutedCard,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.pagePadding,
            18,
            AppTheme.pagePadding,
            8,
          ),
          child: Text(
            '展示创建/收藏的 30 条内容，该列表仅自己可见',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: colors.textTertiary,
            ),
          ),
        ),
      ],
    );
  }
}

/// 48dp 方形按钮 + 标题（可带副标题）
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.asset,
    required this.title,
    required this.colors,
    required this.background,
    this.subtitle = '',
  });

  final String asset;
  final String title;
  final AppColors colors;
  final Color background;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppTheme.listRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.pagePadding),
        child: Row(
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(AppTheme.radiusChip),
              ),
              child: SvgPicture.asset(
                asset,
                width: 20,
                height: 20,
                colorFilter: ColorFilter.mode(
                  colors.textSecondary,
                  BlendMode.srcIn,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: AppTheme.listTitle(colors)),
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(subtitle, style: AppTheme.listSubtitle(colors)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
