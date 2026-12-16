import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/feed_event.dart';

/// 「关注」页顶部的头像条：乐迷团 + 好友/歌手 + 全部好友。
///
/// 尺寸：圆 52、滚动区每格 71、乐迷团单独占左侧 62 宽的固定格，
/// 与滚动区之间一条细竖线；最右固定是「全部好友」。
class FollowStrip extends StatelessWidget {
  const FollowStrip({
    super.key,
    required this.contacts,
    this.showFansGroup = false,
    this.onFansGroup,
    this.onContact,
    this.onAllFriends,
  });

  /// 已经筛过并排好序的候选（歌手在前、好友在后）
  final List<FollowContact> contacts;

  /// 关注的人里有人带乐迷团：决定首位「乐迷团」入口出不出现
  final bool showFansGroup;

  final VoidCallback? onFansGroup;
  final ValueChanged<FollowContact>? onContact;
  final VoidCallback? onAllFriends;

  /// 圆 52 + 间距 9 + 文字 + 上下留白
  static const double height = 96;

  /// 一格的宽度：比圆宽，左右各留出一点间隙
  static const double _slotWidth = 71;

  /// 乐迷团固定格的宽度
  static const double _fansSlotWidth = 62;

  /// 圆直径
  static const double _avatarSize = 52;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      height: height,
      child: Row(
        children: <Widget>[
          if (showFansGroup) ...<Widget>[
            const SizedBox(width: AppTheme.pagePadding),
            _FansGroupSlot(onTap: onFansGroup),
            // 乐迷团和滚动区之间留一条很淡的竖线
            Container(
              width: 0.5,
              height: 40,
              margin: const EdgeInsets.only(left: 5, right: 5),
              color: colors.divider,
            ),
          ],
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: contacts.length + 1,
              padding: EdgeInsets.only(
                left: showFansGroup ? 0 : AppTheme.pagePadding,
                right: AppTheme.pagePadding,
              ),
              itemBuilder: (BuildContext context, int index) {
                if (index == contacts.length) {
                  return _StripSlot(
                    label: '全部好友',
                    onTap: onAllFriends,
                    child: const _AllFriendsAvatar(),
                  );
                }
                final FollowContact contact = contacts[index];
                return _StripSlot(
                  label: contact.user.displayName,
                  onTap: () => onContact?.call(contact),
                  child: _Avatar(
                    url: contact.user.avatarUrl,
                    size: _avatarSize,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 首位「乐迷团」：粉紫渐变圆 + 白色实心爱心
class _FansGroupSlot extends StatelessWidget {
  const _FansGroupSlot({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      width: FollowStrip._fansSlotWidth,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: <Widget>[
            const SizedBox(height: 8),
            Container(
              width: FollowStrip._avatarSize,
              height: FollowStrip._avatarSize,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment(0.6, -1.0),
                  end: Alignment(-0.6, 1.0),
                  colors: AppTheme.fansGroupGradient,
                ),
              ),
              child: SvgPicture.asset(
                AppConstants.musicFansIcon,
                width: 30,
                height: 30,
                colorFilter: ColorFilter.mode(
                  colors.onMedia.withValues(alpha: 0.75),
                  BlendMode.srcIn,
                ),
              ),
            ),
            const SizedBox(height: 9),
            SizedBox(
              width: FollowStrip._fansSlotWidth,
              child: Text(
                '乐迷团',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StripSlot extends StatelessWidget {
  const _StripSlot({required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      width: FollowStrip._slotWidth,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: <Widget>[
            const SizedBox(height: 8),
            child,
            const SizedBox(height: 9),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 圆形头像：图没到、地址为空时露出主题占位色
class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.size});

  final String url;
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

/// 「全部好友」：白底 + 细描边 + 三个点。
///
/// 三个点直接复用列表行尾的 `more.png`（竖排 ⋮）旋转 90° 得到，
/// 不另画一套圆点。
class _AllFriendsAvatar extends StatelessWidget {
  const _AllFriendsAvatar();

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return Container(
      width: FollowStrip._avatarSize,
      height: FollowStrip._avatarSize,
      decoration: BoxDecoration(
        color: colors.card,
        shape: BoxShape.circle,
        border: Border.all(color: colors.divider),
      ),
      alignment: Alignment.center,
      child: RotatedBox(
        quarterTurns: 1,
        child: SvgPicture.asset(
          AppConstants.moreIcon,
          width: 25,
          height: 25,
          colorFilter: ColorFilter.mode(colors.textTertiary, BlendMode.srcIn),
        ),
      ),
    );
  }
}
