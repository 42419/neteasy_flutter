import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';

/// 「确定要清空历史记录吗?」：点「清空」返回 true，其余（取消、点空白处）返回 false。
Future<bool> confirmClearHistory(BuildContext context) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => const _ClearHistoryDialog(),
  );
  return confirmed ?? false;
}

class _ClearHistoryDialog extends StatelessWidget {
  const _ClearHistoryDialog();

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final SearchColors search = AppTheme.searchOf(context);
    return Dialog(
      backgroundColor: colors.card,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 60),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '确定要清空历史记录吗?',
              style: TextStyle(fontSize: 17, color: colors.textPrimary),
            ),
            const SizedBox(height: 26),
            Row(
              children: <Widget>[
                Expanded(
                  child: _PillButton(
                    label: '取消',
                    textColor: colors.textPrimary,
                    borderColor: colors.divider,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PillButton(
                    label: '清空',
                    textColor: colors.onMedia,
                    fillColor: search.dangerFill,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.textColor,
    required this.onTap,
    this.fillColor,
    this.borderColor,
  });

  final String label;
  final Color textColor;
  final Color? fillColor;
  final Color? borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(20),
          border: borderColor == null
              ? null
              : Border.all(color: borderColor!, width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
