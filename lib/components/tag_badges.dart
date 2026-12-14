import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 红底白字标签：原唱、VIP。搜索页结果行与联想下拉的「词」以外标签共用。
///
/// 实心块 20.2×12.7dp（「原唱」两字）：
/// 所以字号 8.5、行高 1.5、左右内边距 1.5——之前 10sp/4dp 内边距会宽出四成。
class FilledTag extends StatelessWidget {
  const FilledTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // 压在彩色实底上的前景色，深浅色都是白（不走 colorsOf 的主题切换）
    final Color onFill = AppTheme.colorsOf(context).onMedia;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 8.5, height: 1.5, color: onFill),
      ),
    );
  }
}

/// 带描边的小角标：原唱、VIP、超清母带，联想里的「听过」「热搜」也是这个样子。
///
/// 描边块 36.2×12.2dp（「超清母带」四字）：描边 0.6、左右内边距 0.5，
/// 字号 8.5 配行高 1.25 正好 12dp 高。描边细、留白小，才有那种「角标」感。
class OutlineTag extends StatelessWidget {
  const OutlineTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 0.5),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 0.6),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 8.5, height: 1.25, color: color),
      ),
    );
  }
}
