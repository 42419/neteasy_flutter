import 'package:flutter/foundation.dart';

import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/feed_event.dart';

/// 「关注」页数据：动态流 + 顶部头像条的人。
///
/// 两个接口并行发：动态流失败才算整页失败，头像条只是装饰，失败就空着；
/// 反过来头像条失败也不该把已经拿到的动态清掉。
///
/// 关注流的展示规则：**只显示近 3 天的动态**（昨天与 2 天前两条之后
/// 直接到底，没有用更旧的补足）。3 天内没有就显示空态，
/// 「查看全部动态」去完整的动态列表（还没做）。
class FollowStore extends ChangeNotifier {
  FollowStore(this._repo, {this.loggedInProvider});

  /// 每页条数，和默认一致
  static const int pageSize = 20;

  /// 「近 3 天」的界线
  static const Duration window = Duration(days: 3);

  final NcmRepository _repo;

  /// 是否已登录。返回 false 时不发请求，页面显示登录引导
  final bool Function()? loggedInProvider;

  List<FeedEvent> _events = const <FeedEvent>[];
  List<FollowContact> _contacts = const <FollowContact>[];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  String? _refreshError;

  /// 并发只认最后一次：登录态变化和下拉刷新可能先后触发
  int _generation = 0;
  bool _disposed = false;

  /// 已取到的动态（未裁剪，页面按标签过滤后再走 [visibleOf]）
  List<FeedEvent> get events => _events;

  List<FollowContact> get contacts => _contacts;

  /// 只有首次加载（还没有内容）才置 true，之后刷新保留旧内容
  bool get loading => _loading;

  /// 是否完成过一次登录态下的加载（成功、空列表或失败都算）。
  /// 页面据此区分「还没拉过 / 首次加载中 → 骨架」与「拉过但确实没有动态 → 空态」。
  bool get loaded => _loaded;

  /// 只在完全没有数据时才有值
  String? get error => _error;

  /// 保留旧内容刷新失败时的提示；下次加载或登出时清空
  String? get refreshError => _refreshError;

  /// 有没有人带乐迷团：决定头像条首位要不要出现「乐迷团」
  bool get hasFansGroup => _contacts.any((FollowContact c) => c.hasFansGroup);

  /// 头像条要显示的人：歌手在前、互关好友在后。
  ///
  /// 条序是「乐迷团 → 关注的歌手 → 互关好友 → 全部好友」，
  /// 而接口 `scene=0` 的记录顺序不保证这个分组，所以这里稳定排序。
  List<FollowContact> get stripContacts {
    final List<FollowContact> all = _contacts
        .where((FollowContact c) => c.fitsStrip)
        .toList(growable: false);
    return <FollowContact>[
      ...all.where((FollowContact c) => c.isArtist),
      ...all.where((FollowContact c) => !c.isArtist),
    ];
  }

  /// 关注流的展示规则：只保留近 3 天内的动态（时间缺失的按近期处理，
  /// 免得被无声丢掉）。输入必须已按时间倒序。
  static List<FeedEvent> visibleOf(List<FeedEvent> all, {DateTime? now}) {
    if (all.isEmpty) {
      return all;
    }
    final int cutoff = (now ?? DateTime.now())
        .subtract(window)
        .millisecondsSinceEpoch;
    return all
        .where((FeedEvent e) => e.timeMs <= 0 || e.timeMs >= cutoff)
        .toList(growable: false);
  }

  /// 拉第一页。未登录时清空并返回。
  Future<void> load() async {
    final bool loggedIn = loggedInProvider?.call() ?? false;
    if (!loggedIn) {
      _generation++;
      _events = const <FeedEvent>[];
      _contacts = const <FollowContact>[];
      _loading = false;
      _loaded = false;
      _error = null;
      _refreshError = null;
      _safeNotify();
      return;
    }

    final int generation = ++_generation;
    _refreshError = null;
    // 首次加载（以及上次失败后的重试）才回骨架；空列表加载完成后下拉刷新
    // 要继续显示空态，不能把 loaded 清掉又闪回骨架。
    final bool firstLoad = !_loaded || _error != null;
    if (_events.isEmpty && firstLoad) {
      _loading = true;
      _loaded = false;
      _error = null;
      _safeNotify();
    }

    final Future<Result<FeedPage>> pageFuture = _repo.followEvents(
      pagesize: pageSize,
      // 刷新要拿最新的：带上时间戳绕过后端读缓存
      refresh: true,
    );
    final Future<Result<List<FollowContact>>> contactsFuture = _repo
        .followContacts();
    final Result<FeedPage> page = await pageFuture;
    final Result<List<FollowContact>> contacts = await contactsFuture;

    if (_disposed || generation != _generation) {
      return;
    }

    switch (page) {
      case Ok(:final FeedPage value):
        _events = value.events;
        _error = null;
      case Err(:final AppError error):
        // 有旧内容就留着，只有第一次就失败才当整页错误
        if (_events.isEmpty) {
          _error = error.message;
        } else {
          _refreshError = error.message;
        }
    }
    if (contacts is Ok<List<FollowContact>>) {
      _contacts = contacts.value;
    }
    _loading = false;
    _loaded = true;
    _safeNotify();
  }

  /// 登出时清干净，不要把上一个账号的关心流留给下一个人
  void reset() {
    _generation++;
    _events = const <FeedEvent>[];
    _contacts = const <FollowContact>[];
    _loading = false;
    _loaded = false;
    _error = null;
    _refreshError = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
