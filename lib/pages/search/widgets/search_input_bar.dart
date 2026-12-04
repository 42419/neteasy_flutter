import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';

/// 搜索页顶栏：返回箭头 + 圆角输入框（放大镜、输入、清除、「搜索」）。
///
/// 输入框没内容时显示 [hint]（默认搜索词，如「情非得已 庾澄庆」）。
class SearchInputBar extends StatelessWidget {
  const SearchInputBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onBack,
    required this.onChanged,
    required this.onSubmit,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final VoidCallback onBack;
  final ValueChanged<String> onChanged;

  /// 点「搜索」或键盘上的搜索键
  final VoidCallback onSubmit;
  final VoidCallback onClear;

  static const double height = 36;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return SizedBox(
      height: 52,
      child: Row(
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onBack,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.pagePadding,
                8,
                10,
                8,
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 22,
                color: colors.textPrimary,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: height,
              margin: const EdgeInsets.only(right: AppTheme.pagePadding),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(height / 2),
              ),
              child: Row(
                children: <Widget>[
                  SvgPicture.asset(
                    'assets/icons/search.svg',
                    width: 20,
                    height: 20,
                    colorFilter: ColorFilter.mode(
                      colors.textTertiary,
                      BlendMode.srcIn,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      maxLines: 1,
                      cursorColor: AppTheme.brand,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(fontSize: 16, color: colors.textPrimary),
                      decoration: InputDecoration.collapsed(
                        hintText: hint,
                        hintStyle: TextStyle(
                          fontSize: 16,
                          color: colors.textTertiary,
                        ),
                      ),
                      onChanged: onChanged,
                      onSubmitted: (_) => onSubmit(),
                    ),
                  ),
                  // 有内容才显示清除
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder:
                        (
                          BuildContext context,
                          TextEditingValue value,
                          Widget? child,
                        ) {
                          if (value.text.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onClear,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Icon(
                                Icons.cancel_rounded,
                                size: 18,
                                color: colors.textTertiary,
                              ),
                            ),
                          );
                        },
                  ),
                  Container(width: 1, height: 14, color: colors.divider),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSubmit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        '搜索',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
