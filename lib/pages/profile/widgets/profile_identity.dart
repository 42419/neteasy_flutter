import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/profile_summary.dart';
import '../../../viewmodels/user_profile.dart';

/// 头像、昵称、会员徽章、性别与徽章数、四项统计。
///
/// 整块压在深色的模糊头部上，文字一律用头部前景色（白，见 [ProfileColors]），
/// 不跟主题走；SVIP 昵称是金色。
class ProfileIdentity extends StatelessWidget {
  const ProfileIdentity({super.key, required this.user, required this.data});

  final UserProfile user;
  final ProfileSummary data;

  /// 头像直径（截图量出来 73dp）
  static const double avatarSize = 73;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final ProfileColors profileColors = AppTheme.profileOf(context);
    return Column(
      children: <Widget>[
        const SizedBox(height: 12),
        _buildAvatar(colors, profileColors),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                user.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.2,
                  // SVIP 昵称是金色，普通用户和 VIP 都是白
                  color: data.svipActive
                      ? profileColors.svipName
                      : profileColors.onHeader,
                ),
              ),
            ),
            if (data.vipLabel.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              _VipLevelBadge(data: data),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (user.gender != 0)
              SvgPicture.asset(
                user.isFemale
                    ? AppConstants.profileGenderFemaleIcon
                    : AppConstants.profileGenderMaleIcon,
                width: 11,
                height: 11,
                colorFilter: ColorFilter.mode(
                  user.isFemale
                      ? profileColors.genderFemale
                      : profileColors.genderMale,
                  BlendMode.srcIn,
                ),
              ),
            if (user.gender != 0 && data.badgeCount != null)
              Text(' · ', style: _onHeaderCaption(colors, profileColors)),
            // 徽章数拿不到就整段不画，不显示「0枚徽章」
            if (data.badgeCount != null) ...<Widget>[
              SvgPicture.asset(
                AppConstants.profileBadgeIcon,
                width: 13,
                height: 14,
                colorFilter: ColorFilter.mode(
                  profileColors.onHeaderSecondary,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '${data.badgeCount}枚徽章',
                style: _onHeaderCaption(colors, profileColors),
              ),
            ],
          ],
        ),
        const SizedBox(height: 18),
        _StatsRow(user: user, data: data),
        const SizedBox(height: 20),
      ],
    );
  }

  /// 头部上的小字：白 80%
  TextStyle _onHeaderCaption(AppColors colors, ProfileColors profileColors) =>
      AppTheme.caption(colors).copyWith(color: profileColors.onHeaderSecondary);

  Widget _buildAvatar(AppColors colors, ProfileColors profileColors) {
    return Container(
      width: avatarSize,
      height: avatarSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: profileColors.avatarRing, width: 2),
        boxShadow: <BoxShadow>[
          // 官方头像外面有一圈很淡的白光，别调太亮，否则糊成一坨
          BoxShadow(
            color: profileColors.avatarGlow,
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipOval(
        child: user.avatarUrl.isEmpty
            ? ColoredBox(
                color: colors.placeholder,
                child: Icon(Icons.person, color: colors.textTertiary),
              )
            : CoverImage(url: user.avatarUrl, logicalWidth: avatarSize),
      ),
    );
  }
}

/// 昵称旁的会员徽章：直接用整套等级图标（52×16，按高度 16 显示）
class _VipLevelBadge extends StatelessWidget {
  const _VipLevelBadge({required this.data});

  final ProfileSummary data;

  @override
  Widget build(BuildContext context) {
    final String kind = data.svipActive ? 'svip' : 'vip';
    // 图标只做到 7 级，更高的等级先按 7 显示
    final int level = data.vipLevel.clamp(1, 7);
    return SvgPicture.asset(AppConstants.vipLevelIcon(kind, level), height: 16);
  }
}

/// 关注 / 粉丝 / 等级 / 听歌小时数
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.user, required this.data});

  final UserProfile user;
  final ProfileSummary data;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final ProfileColors profileColors = AppTheme.profileOf(context);

    /// 一项统计。[prefix] 是数字前面的固定文字（如 `Lv.`）：
    /// 它和数字分开画——Dolphin 只有数字字形，字母会掉回系统字体，
    /// 一整串塞进 Dolphin 反而一行两种字形
    Widget item(String value, String label, {String prefix = ''}) {
      final TextStyle valueStyle = TextStyle(
        fontSize: 14,
        height: 1.2,
        fontWeight: FontWeight.w400,
        color: profileColors.onHeader,
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                if (prefix.isNotEmpty)
                  TextSpan(text: prefix, style: valueStyle),
                TextSpan(text: value, style: AppTheme.numeric(valueStyle)),
              ],
            ),
          ),
          if (label.isNotEmpty) ...<Widget>[
            const SizedBox(width: 3),
            Text(
              label,
              style: AppTheme.caption(colors)
                  .copyWith(color: profileColors.onHeaderSecondary),
            ),
          ],
        ],
      );
    }

    // 等级缺失（0）和听歌时长未知（null）的项直接不画，别摆出 Lv.0 / 0 小时
    final List<Widget> items = <Widget>[
      item('${user.follows}', '关注'),
      item('${user.followeds}', '粉丝'),
      if (user.level > 0) item('${user.level}', '', prefix: 'Lv.'),
      if (data.listenHours != null) item('${data.listenHours}', '小时'),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (int i = 0; i < items.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 18),
          items[i],
        ],
      ],
    );
  }
}
