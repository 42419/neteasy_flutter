import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 红底白字标签：原唱、VIP。搜索页与歌单详情页共用。
class FilledTag extends StatelessWidget {
  const FilledTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // 压在彩色实底上的前景色，深浅色都是白（不走 colorsOf 的主题切换）
    final Color onFill = AppTheme.colorsOf(context).onMedia;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, height: 1.5, color: onFill),
      ),
    );
  }
}

/// 带描边的小角标：原唱、VIP、超清母带，联想里的「听过」「热搜」也是这个样子。
class OutlineTag extends StatelessWidget {
  const OutlineTag({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 0.8),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, height: 1.4, color: color),
      ),
    );
  }
}
