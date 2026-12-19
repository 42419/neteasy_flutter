import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/ncm_repository.dart';
import '../utils/result.dart';
import '../viewmodels/login_qr.dart';
import '../viewmodels/user_profile.dart';

enum SessionRestoreState { restoring, authenticated, guest, failed }

/// 登录会话：扫码流程 + 登录态。
///
/// cookie 的读写由 [ApiClient] 负责（构造时从本地恢复，收到 Set-Cookie 就落盘），
/// 这里只维护「当前是谁」，以及二维码的轮询状态机。
class SessionStore extends ChangeNotifier {
  SessionStore(
    this._repo,
    this._api, {
    this.pollInterval = const Duration(seconds: 2),
  });

  /// 轮询间隔：页面默认 2 秒一次；测试可以调短
  final Duration pollInterval;

  /// 连续失败多少次后停止轮询（网络抖动不该让二维码直接作废）
  static const int maxPollFailures = 3;

  final NcmRepository _repo;
  final ApiClient _api;

  UserProfile? _profile;
  SessionRestoreState _restoreState = SessionRestoreState.restoring;
  String? _restoreError;
  Future<void>? _restoreInFlight;

  /// 只认当前身份：扫码成功或登出后，先前在途的恢复结果必须作废
  int _authEpoch = 0;
  QrLoginState _qrState = QrLoginState.idle;
  Uint8List? _qrBytes;
  String? _qrError;

  /// 每次刷新 +1，旧的轮询协程靠它自杀，避免两个二维码互相覆盖
  int _generation = 0;
  bool _disposed = false;

  /// 应用在后台时暂停二维码轮询；只停请求，不取消当前二维码。
  bool _backgroundPaused = false;
  Completer<void>? _resumeWait;

  UserProfile? get profile => _profile;
  SessionRestoreState get restoreState => _restoreState;
  bool get restoring => _restoreState == SessionRestoreState.restoring;
  bool get restoreFailed => _restoreState == SessionRestoreState.failed;
  String? get restoreError => _restoreError;

  /// 本地有登录凭证；恢复失败时它仍是该账号，不能按游客处理
  bool get hasLocalLogin => _api.loggedIn;

  /// 有凭证但没确认成功：网络错误不能当成未登录，更不能清掉账号数据
  bool get authUncertain => restoreFailed && hasLocalLogin;
  bool get loggedIn => _profile != null;
  int? get uid => _profile?.uid;

  QrLoginState get qrState => _qrState;

  /// 已解码的二维码位图；同一实例重复使用，页面 rebuild 不会闪
  Uint8List? get qrBytes => _qrBytes;
  String? get qrError => _qrError;

  /// 登录/登出后通知外部（首页要重新拉每日推荐）
  VoidCallback? onLoginChanged;

  /// 页面里点重试时优先走启动编排器，让它重新应用快照与刷新页面
  Future<void> Function()? onRetryRestore;

  Future<void> retryRestore() {
    final Future<void> Function()? retry = onRetryRestore;
    return retry != null ? retry() : restore();
  }

  /// 冷启动恢复登录态：cookie 已在 ApiClient 里加载好，这里只确认一次。
  ///
  /// 用 `/user/account` 而不是 `/login/status`：后者登录后返回的 uid
  /// 仍是设备游客 id，拿它查用户详情会 404。
  Future<void> restore() {
    final Future<void>? pending = _restoreInFlight;
    if (pending != null) {
      return pending;
    }
    _restoreState = SessionRestoreState.restoring;
    _restoreError = null;
    _safeNotify();
    // 保存并返回 whenComplete 的派生 Future，失败路径由 _restore 全部兜住
    late final Future<void> tracked;
    tracked = _restore().whenComplete(() {
      if (identical(_restoreInFlight, tracked)) {
        _restoreInFlight = null;
      }
    });
    _restoreInFlight = tracked;
    return tracked;
  }

  Future<void> _restore() async {
    final int epoch = _authEpoch;
    try {
      final Result<UserProfile?> result = await _repo.accountProfile();
      if (_disposed || epoch != _authEpoch) {
        return;
      }
      switch (result) {
        case Ok(:final UserProfile? value):
          if (value != null) {
            _profile = value;
            _restoreState = SessionRestoreState.authenticated;
            _restoreError = null;
          } else {
            // 服务端明确否认凭证才是未登录；清掉失效 cookie，避免继续带着它请求
            _profile = null;
            _restoreState = SessionRestoreState.guest;
            _restoreError = null;
            _safeNotify();
            try {
              await _api.clearCookies();
            } catch (error) {
              debugPrint('清理失效登录凭证失败：$error');
            }
            return;
          }
        case Err(:final AppError error):
          _restoreState = SessionRestoreState.failed;
          _restoreError = error.message;
      }
    } catch (error) {
      debugPrint('登录态恢复失败：$error');
      _restoreState = SessionRestoreState.failed;
      _restoreError = '登录态恢复失败，请检查网络后重试';
    }
    _safeNotify();
  }

  /// 生成二维码并开始轮询。重复调用会作废上一次的轮询。
  Future<void> startQrLogin() async {
    final int generation = ++_generation;
    _qrState = QrLoginState.loading;
    _qrBytes = null;
    _qrError = null;
    _safeNotify();

    final Result<String> keyResult = await _repo.qrKey();
    if (_disposed || generation != _generation) {
      return;
    }
    final String key = keyResult is Ok<String> ? keyResult.value : '';
    if (key.isEmpty) {
      _qrState = QrLoginState.failed;
      _qrError = keyResult is Err<String>
          ? keyResult.error.message
          : '获取二维码 key 失败';
      _safeNotify();
      return;
    }

    final Result<String> imageResult = await _repo.qrImage(key);
    if (_disposed || generation != _generation) {
      return;
    }
    final String dataUrl = imageResult is Ok<String> ? imageResult.value : '';
    final Uint8List? bytes = _decodeDataUrl(dataUrl);
    if (bytes == null) {
      _qrState = QrLoginState.failed;
      _qrError = imageResult is Err<String>
          ? imageResult.error.message
          : '二维码生成失败';
      _safeNotify();
      return;
    }

    _qrBytes = bytes;
    _qrState = QrLoginState.waiting;
    _safeNotify();
    _poll(generation, key);
  }

  /// 递归等待而不是 Timer.periodic：请求慢时不会堆叠出并发轮询
  Future<void> _poll(int generation, String key) async {
    int failures = 0;
    while (!_disposed && generation == _generation) {
      await Future<void>.delayed(pollInterval);
      if (_disposed || generation != _generation) {
        return;
      }
      await _waitWhilePaused(generation);
      if (_disposed || generation != _generation) {
        return;
      }

      final Result<int> result = await _repo.qrCheck(key);
      if (_disposed || generation != _generation) {
        return;
      }

      if (result is Err<int>) {
        failures++;
        if (failures >= maxPollFailures) {
          _qrState = QrLoginState.failed;
          _qrError = '网络不稳定，请点击刷新';
          _safeNotify();
          return;
        }
        continue;
      }
      failures = 0;

      switch ((result as Ok<int>).value) {
        case 801:
          _qrState = QrLoginState.waiting;
        case 802:
          _qrState = QrLoginState.scanned;
        case 800:
          // 过期：停止轮询，等用户点刷新
          _qrState = QrLoginState.expired;
          _safeNotify();
          return;
        case 803:
          // 803 只代表登录凭证已下发，账号信息还没拿到就不算登录成功：
          // 先拉资料，失败则进入可刷新的失败态，否则页面会停在假成功且没有重试入口
          final UserProfile? profile = await _fetchProfile(generation);
          if (_disposed || generation != _generation) {
            return;
          }
          if (profile == null) {
            _qrState = QrLoginState.failed;
            _qrError = '登录成功，但获取账号信息失败，请点击刷新';
            _safeNotify();
            return;
          }
          _profile = profile;
          _authEpoch++;
          _restoreState = SessionRestoreState.authenticated;
          _restoreError = null;
          _qrState = QrLoginState.success;
          _qrError = null;
          _safeNotify();
          onLoginChanged?.call();
          return;
        default:
          // 未知状态码按「继续等」处理，避免一次异常响应就断掉流程
          break;
      }
      _safeNotify();
    }
  }

  /// 只负责取资料；是否落成登录态由调用方在确认代次后决定。
  Future<UserProfile?> _fetchProfile(int generation) async {
    try {
      final Result<UserProfile?> result = await _repo.accountProfile();
      if (_disposed || generation != _generation) {
        return null;
      }
      return result is Ok<UserProfile?> ? result.value : null;
    } catch (_) {
      return null;
    }
  }

  /// 退出扫码页：停轮询、回到初始态
  void cancelQrLogin() {
    _generation++;
    _wakePausedPoll();
    _qrState = QrLoginState.idle;
    _qrBytes = null;
    _qrError = null;
    _safeNotify();
  }

  /// 登出：清本地 cookie（后端没有 /logout 路由）
  Future<void> logout() async {
    await _api.clearCookies();
    if (_disposed) {
      return;
    }
    _profile = null;
    _authEpoch++;
    _restoreState = SessionRestoreState.guest;
    _restoreError = null;
    _generation++;
    _wakePausedPoll();
    _qrState = QrLoginState.idle;
    _qrBytes = null;
    _qrError = null;
    _safeNotify();
    onLoginChanged?.call();
  }

  /// `data:image/png;base64,...` → 位图字节
  Uint8List? _decodeDataUrl(String dataUrl) {
    final int mark = dataUrl.indexOf('base64,');
    if (mark < 0) {
      return null;
    }
    try {
      return base64Decode(dataUrl.substring(mark + 7));
    } catch (_) {
      return null;
    }
  }

  /// 应用退到后台：轮询在下次等待处停住，不再每 2 秒发请求。
  void pauseBackground() {
    _backgroundPaused = true;
  }

  /// 回到前台：放行暂停中的轮询；二维码本身仍由原来的 800 过期逻辑管理。
  void resumeForeground() {
    _backgroundPaused = false;
    final Completer<void>? waiter = _resumeWait;
    _resumeWait = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
  }

  Future<void> _waitWhilePaused(int generation) async {
    // 用 while 而不是 if：刚唤醒又立刻退后台时，要继续停在暂停点；
    // cancel/logout 唤醒时代次已变，直接放行让 _poll 走到上面的代次检查退出。
    while (_backgroundPaused && !_disposed && generation == _generation) {
      final Completer<void> waiter = _resumeWait ??= Completer<void>();
      await waiter.future;
    }
  }

  /// 取消/登出/销毁时叫醒停在暂停点上的旧轮询，让它看到代次变化后退出。
  void _wakePausedPoll() {
    final Completer<void>? waiter = _resumeWait;
    _resumeWait = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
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
    _wakePausedPoll();
    super.dispose();
  }
}
