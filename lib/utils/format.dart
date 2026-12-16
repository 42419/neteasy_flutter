/// 格式化工具（纯函数，无状态）。
library;

/// 播放量/收藏数：`1.2万` / `3.4亿`。
///
/// 按网易云 App 的口径（万/亿），与本机其他项目用的 `w` 不同，别混用。
String formatCount(int count) {
  if (count <= 0) {
    return '0';
  }
  if (count >= 100000000) {
    return '${(count / 100000000).toStringAsFixed(1)}亿';
  }
  if (count >= 10000) {
    return '${(count / 10000).toStringAsFixed(1)}万';
  }
  return '$count';
}

/// 毫秒时长 → `mm:ss`；不足一分钟也补零。
String formatDuration(int milliseconds) {
  if (milliseconds <= 0) {
    return '00:00';
  }
  final int totalSeconds = milliseconds ~/ 1000;
  final int minutes = totalSeconds ~/ 60;
  final int seconds = totalSeconds % 60;
  final String mm = minutes.toString().padLeft(2, '0');
  final String ss = seconds.toString().padLeft(2, '0');
  return '$mm:$ss';
}

/// 歌单总时长 → 「211首 · 大于5小时」里的时长部分。
///
/// 口径：超过 5 小时固定写「大于5小时」，
/// 不足 1 小时写「小于1小时」，中间档用「X小时Y分」（整点省略分钟）。
/// 时长未知（<=0）返回空串，调用方只显示首数。
String formatPlaylistDuration(int milliseconds) {
  if (milliseconds <= 0) {
    return '';
  }
  const int oneHourMs = 60 * 60 * 1000;
  const int fiveHoursMs = 5 * oneHourMs;
  if (milliseconds > fiveHoursMs) {
    return '大于5小时';
  }
  if (milliseconds < oneHourMs) {
    return '小于1小时';
  }
  final int totalMinutes = milliseconds ~/ 60000;
  final int hours = totalMinutes ~/ 60;
  final int minutes = totalMinutes % 60;
  return minutes == 0 ? '$hours小时' : '$hours小时$minutes分';
}

/// 动态列表的发布时间：今天 `HH:mm`、昨天 `昨天 HH:mm`、今年 `M月D日`。
///
/// 关注流按这套口径显示（昨天 12:00、12月13日）。
String formatFeedTime(int milliseconds, {DateTime? now}) {
  if (milliseconds <= 0) {
    return '';
  }
  final DateTime time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  final DateTime current = now ?? DateTime.now();
  final DateTime today = DateTime(current.year, current.month, current.day);
  final DateTime day = DateTime(time.year, time.month, time.day);
  final int diffDays = today.difference(day).inDays;
  final String hh = time.hour.toString().padLeft(2, '0');
  final String mm = time.minute.toString().padLeft(2, '0');
  if (diffDays == 0) {
    return '$hh:$mm';
  }
  if (diffDays == 1) {
    return '昨天 $hh:$mm';
  }
  return formatMonthDay(milliseconds, now: current);
}

/// 毫秒时间戳 → `11月26日`。
///
/// 关注页的动态按这个口径显示发布时间（不是「2 天前」）。
/// 不是今年的动态要带上年份，否则去年的 11 月看起来像今年的。
String formatMonthDay(int milliseconds, {DateTime? now}) {
  if (milliseconds <= 0) {
    return '';
  }
  final DateTime time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  final int thisYear = (now ?? DateTime.now()).year;
  if (time.year != thisYear) {
    return '${time.year}年${time.month}月${time.day}日';
  }
  return '${time.month}月${time.day}日';
}

/// 毫秒时间戳 → 「刚刚 / 12分钟前 / 3小时前 / 2天前 / 11月20日」。
///
/// 评论、动态详情用的是相对时间；超过 30 天就退回日期，
/// 免得出现「800天前」这种没人读得懂的数字。
String formatRelativeTime(int milliseconds, {DateTime? now}) {
  if (milliseconds <= 0) {
    return '';
  }
  final DateTime time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  final DateTime current = now ?? DateTime.now();
  final Duration diff = current.difference(time);
  if (diff.inSeconds < 60) {
    return '刚刚';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}分钟前';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}小时前';
  }
  if (diff.inDays < 30) {
    return '${diff.inDays}天前';
  }
  return formatMonthDay(milliseconds, now: current);
}
