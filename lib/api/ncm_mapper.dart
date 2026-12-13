/// 网易云原始 JSON → viewmodels 的统一入口，按领域实现在 `mapper/` 下。
///
/// 两条不变式：
/// - 容错只在这一层做：字段缺失返回 null 交给上层过滤，页面里不做 `as` 强转
/// - 时间、计数、封面的归一化统一走 `mapper/json_utils.dart`，别在 mapper 里各写一份
library;

export 'mapper/event_mapper.dart';
export 'mapper/home_block_mapper.dart';
export 'mapper/home_entry_mapper.dart';
export 'mapper/json_utils.dart';
export 'mapper/library_mapper.dart';
export 'mapper/player_mapper.dart';
export 'mapper/playlist_detail_mapper.dart';
export 'mapper/profile_mapper.dart';
export 'mapper/search_mapper.dart';
export 'mapper/track_mapper.dart';
