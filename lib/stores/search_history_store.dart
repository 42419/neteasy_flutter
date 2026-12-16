import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 搜索历史：最近搜过的词，最新的在最前面，存在本地。
///
/// 历史只在本机，不走服务端；App 的「搜索历史」也是本地记录。
class SearchHistoryStore extends ChangeNotifier {
  SearchHistoryStore({Future<SharedPreferences> Function()? prefs, int? uid})
    : _prefs = prefs ?? SharedPreferences.getInstance,
      _storageKey = storageKeyFor(uid);

  /// 存储用的键
  static const String storageKey = 'search_history';

  /// 未登录沿用旧键；登录账号各用一份，避免换号后看到上一位用户的搜索词。
  /// 旧键不迁移给账号：里面可能混有上一位用户的历史，只当游客数据保留。
  static String storageKeyFor(int? uid) =>
      uid == null ? storageKey : '${storageKey}_$uid';

  /// 最多留多少条，超过的把最旧的挤掉
  static const int maxItems = 30;

  final Future<SharedPreferences> Function() _prefs;
  final String _storageKey;

  List<String> _items = const <String>[];
  bool _loaded = false;

  /// 已经 dispose 过。历史词会在页面退出后还有在途的写盘，那之后 notify 就是
  /// "used after being disposed"。
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// 历史词，最新的在前
  List<String> get items => _items;

  bool get isEmpty => _items.isEmpty;

  /// 是否已经从本地读过（读之前 [items] 是空的，不要当作「没有历史」）
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final SharedPreferences prefs = await _prefs();
      _items = List<String>.unmodifiable(
        prefs.getStringList(_storageKey) ?? const <String>[],
      );
    } catch (error) {
      // 读失败按「没有历史」处理，不该把异常抛给页面初始化
      debugPrint('搜索历史读取失败：$error');
    }
    _loaded = true;
    _safeNotify();
  }

  /// 记一条：去掉首尾空白，已经有的挪到最前面，不会重复。
  Future<void> add(String keyword) async {
    final String word = keyword.trim();
    if (word.isEmpty) {
      return;
    }
    final List<String> next = <String>[
      word,
      ..._items.where((String item) => item != word),
    ];
    if (next.length > maxItems) {
      next.removeRange(maxItems, next.length);
    }
    await _save(next);
  }

  /// 删掉一条（长按历史词时用）。
  Future<void> remove(String keyword) async {
    if (!_items.contains(keyword)) {
      return;
    }
    await _save(_items.where((String item) => item != keyword).toList());
  }

  /// 清空。
  Future<void> clear() async {
    if (_items.isEmpty) {
      return;
    }
    await _save(const <String>[]);
  }

  Future<void> _save(List<String> next) async {
    // 先更新内存再落盘：界面立刻变，落盘失败也只是下次启动时丢，不影响本次使用
    _items = List<String>.unmodifiable(next);
    _safeNotify();
    try {
      final SharedPreferences prefs = await _prefs();
      await prefs.setStringList(_storageKey, next);
    } catch (error) {
      // 调用方是 unawaited，这里必须吞掉，否则写盘失败会变成未处理异常
      debugPrint('搜索历史落盘失败：$error');
    }
  }
}
