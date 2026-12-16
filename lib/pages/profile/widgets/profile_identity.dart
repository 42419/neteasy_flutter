import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:svg_animate/svg_animate.dart';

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

  /// 头像直径
  static const double avatarSize = 78;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final ProfileColors profileColors = AppTheme.profileOf(context);
    return Column(
      children: <Widget>[
        const SizedBox(height: 18),
        _buildAvatar(colors, profileColors),
        const SizedBox(height: 18),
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
                  // 深色头部上：SVIP 金色，VIP / 普通用户用头部前景白
                  color: AppTheme.userNameColor(
                    svip: data.svipActive,
                    colors: colors,
                    normal: profileColors.onHeader,
                    svipColor: profileColors.svipName,
                  ),
                ),
              ),
            ),
            if (data.vipLabel.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              _VipLevelBadge(data: data),
            ],
          ],
        ),
        const SizedBox(height: 8),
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
        const SizedBox(height: 23),
        _StatsRow(user: user, data: data),
        // const SizedBox(height: 15),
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
          // 头像外面有一圈很淡的白光，过亮会糊成一片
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

/// 昵称旁的会员徽章：一轮 3.85s 的原速动画，播完停 10 秒再来一轮。
///
/// 切到别的 tab 时 TickerMode 关掉、动画暂停；切回来从第 0 帧重新播一轮，
/// 而不是接着暂停的那一帧继续。静态版 `vipLevelIcon` 给关注流、评论这类
/// 小尺寸场景用。
class _VipLevelBadge extends StatefulWidget {
  const _VipLevelBadge({required this.data});

  final ProfileSummary data;

  @override
  State<_VipLevelBadge> createState() => _VipLevelBadgeState();
}

class _VipLevelBadgeState extends State<_VipLevelBadge> {
  /// 两轮动画之间停多久
  static const Duration _gap = Duration(seconds: 10);

  final AnimatedSvgController _controller = AnimatedSvgController();
  Timer? _gapTimer;

  /// 上一次拿到的 ticker 开关，用来判断这一页是不是刚切回来
  bool? _tickerOn;

  @override
  void initState() {
    super.initState();
    // 资源还没加载时调用会被记住，加载完自动开跑
    _controller.play();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool tickerOn = TickerMode.valuesOf(context).enabled;
    if (_tickerOn == false && tickerOn) {
      // 切回这一页：不管之前播到哪、是不是正停在 10 秒的间隔里，都从第 0 帧重新来
      _restart();
    }
    _tickerOn = tickerOn;
  }

  @override
  void dispose() {
    _gapTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restart() {
    _gapTimer?.cancel();
    _controller.seek(0);
    _controller.play();
  }

  void _onPassCompleted() {
    _gapTimer?.cancel();
    _gapTimer = Timer(_gap, _restart);
  }

  @override
  Widget build(BuildContext context) {
    final String kind = widget.data.svipActive ? 'svip' : 'vip';
    // 图标只做到 7 级，更高的等级先按 7 显示
    final int level = widget.data.vipLevel.clamp(1, 7);
    return AnimatedSvgPicture.asset(
      AppConstants.vipLevelAnimIcon(kind, level),
      height: 16,
      controller: _controller,
      repeat: false,
      onCompleted: _onPassCompleted,
    );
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
