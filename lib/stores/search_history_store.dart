import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 搜索历史：最近搜过的词，最新的在最前面，存在本地。
///
/// 历史只在本机，不走服务端；官方 App 的「搜索历史」也是本地记录。
class SearchHistoryStore extends ChangeNotifier {
  SearchHistoryStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  /// 存储用的键
  static const String storageKey = 'search_history';

  /// 最多留多少条，超过的把最旧的挤掉
  static const int maxItems = 30;

  final Future<SharedPreferences> Function() _prefs;

  List<String> _items = const <String>[];
  bool _loaded = false;

  /// 历史词，最新的在前
  List<String> get items => _items;

  bool get isEmpty => _items.isEmpty;

  /// 是否已经从本地读过（读之前 [items] 是空的，别把它当成「没有历史」）
  bool get loaded => _loaded;

  Future<void> load() async {
    final SharedPreferences prefs = await _prefs();
    _items = List<String>.unmodifiable(
      prefs.getStringList(storageKey) ?? const <String>[],
    );
    _loaded = true;
    notifyListeners();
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
    notifyListeners();
    final SharedPreferences prefs = await _prefs();
    await prefs.setStringList(storageKey, next);
  }
}
