import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../components/cover_image.dart';
import '../../../constants/app_constants.dart';
import '../../../theme/app_theme.dart';
import '../../../viewmodels/user_profile.dart';
import '../../search/search_page.dart';

/// 「我的」页顶部工具栏：菜单 / 添加状态（或小头像 + 昵称）/ 新建 / 搜索 / 更多。
///
/// 中间那段必须落在屏幕正中。用 Expanded 居中会被左右按钮的宽度差带偏
/// （左边 1 个、右边 3 个），所以整条用 Stack，三段各自对齐。
///
/// [collapsed] 为 true 时（头像区已经滚上去）中间换成小头像 + 昵称。
///
/// 颜色由外面传：工具栏压在深色模糊头部上时是白的，头部滚走后要换回正文色，
/// 这个渐变取决于滚动距离，页面算好再传进来。
class ProfileTopBar extends StatefulWidget {
  const ProfileTopBar({
    super.key,
    required this.user,
    required this.collapsed,
    required this.color,
    required this.mutedColor,
  });

  /// 冷启动骨架期还没有用户资料：中间保持「+ 添加状态」，不画折叠后的头像昵称。
  final UserProfile? user;

  /// 头像区已滚出视口：中间换成小头像 + 昵称
  final bool collapsed;

  /// 图标和昵称的颜色
  final Color color;

  /// 「+ 添加状态」这类弱提示的颜色
  final Color mutedColor;

  /// 工具栏高度（不含状态栏）
  static const double height = 56;

  @override
  State<ProfileTopBar> createState() => _ProfileTopBarState();
}

class _ProfileTopBarState extends State<ProfileTopBar> {
  /// 每翻一次「折叠 / 未折叠」就换一个 key：A→B→A 回切时如果复用旧 key，
  /// 还没退场的同 key 旧条目会和当前 child 撞 key（Duplicate keys found）。
  int _toggle = 0;
  late bool _showCollapsed;

  bool get _collapsedTarget => widget.collapsed && widget.user != null;

  @override
  void initState() {
    super.initState();
    _showCollapsed = _collapsedTarget;
  }

  @override
  void didUpdateWidget(covariant ProfileTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool next = _collapsedTarget;
    if (next != _showCollapsed) {
      _showCollapsed = next;
      _toggle += 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final UserProfile? user = widget.user;
    final bool collapsed = _showCollapsed;
    final Color color = widget.color;
    final Color mutedColor = widget.mutedColor;
    return SizedBox(
      height: ProfileTopBar.height,
      child: Stack(
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: 4),
                IconButton(
                  // 侧栏还没做，先只占位
                  onPressed: () {},
                  icon: const Icon(Icons.menu_rounded, size: 25),
                  color: color,
                  tooltip: '菜单',
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: collapsed && user != null
                  ? Row(
                      key: ValueKey<String>('collapsed-$_toggle'),
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ClipOval(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: user.avatarUrl.isEmpty
                                ? ColoredBox(color: colors.placeholder)
                                : CoverImage(
                                    url: user.avatarUrl,
                                    logicalWidth: 24,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          user.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.2,
                            color: color,
                          ),
                        ),
                      ],
                    )
                  : TextButton(
                      key: ValueKey<String>('expanded-$_toggle'),
                      onPressed: () {},
                      child: Text(
                        '+ 添加状态',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                      ),
                    ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  onPressed: () {},
                  icon: SvgPicture.asset(
                    AppConstants.addIcon,
                    width: 18,
                    height: 18,
                    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                  ),
                  tooltip: '新建',
                ),
                IconButton(
                  onPressed: () => SearchPage.open(context),
                  icon: SvgPicture.asset(
                    AppConstants.searchIcon,
                    width: 18,
                    height: 18,
                    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                  ),
                  tooltip: '搜索',
                ),
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.more_vert_rounded, size: 24),
                  color: color,
                  tooltip: '更多',
                ),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
