import 'dart:async';

import 'package:flutter/foundation.dart';

import '../viewmodels/home_snapshot.dart';
import 'home_store.dart';
import 'session_store.dart';

/// 冷启动的账号确认流程：把「恢复中 / 已登录 / 游客 / 失败」真正接到首页与页面。
///
/// 有本地凭证但账号接口失败，只能说明此刻无法确认是谁；不能清 cookie、
/// 清快照或按游客重拉首页。先用旧账号快照只读展示，后台退避重试，
/// 等接口给出明确结果后再决定是继续该账号还是清掉失效凭证。
class SessionBootstrap {
  SessionBootstrap({
    required this.session,
    required this.home,
    required this.cached,
    required this.loadProfile,
    required this.loadFollow,
    this.retryDelays = const <Duration>[
      Duration(seconds: 3),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 20),
      Duration(seconds: 30),
    ],
  }) {
    session.onRetryRestore = retry;
    session.addListener(_onSessionChanged);
  }

  final SessionStore session;
  final HomeStore home;
  final HomeSnapshot? cached;
  final VoidCallback loadProfile;
  final VoidCallback loadFollow;
  final List<Duration> retryDelays;

  Timer? _retryTimer;
  int _retryIndex = 0;
  bool _started = false;
  bool _disposed = false;
  bool _paused = false;
  bool _retryPending = false;
  Future<void>? _active;

  /// 同步铺好能确定的启动内容，再等一次账号确认；失败会自行退避重试。
  Future<void> start() {
    if (_disposed) {
      return Future<void>.value();
    }
    if (_started) {
      return _active ?? Future<void>.value();
    }
    _started = true;
    _preparePreview();
    return _attemptOnce();
  }

  void _preparePreview() {
    if (session.hasLocalLogin) {
      // 有凭证：只铺属于这个账号的登录快照；游客快照不属于当前凭证。
      final HomeSnapshot? snapshot = cached;
      if (snapshot != null && snapshot.loggedIn && snapshot.uid != null) {
        home.preview(snapshot);
      }
      return;
    }
    // 没有凭证：只有已确认是游客的快照能立即读；登录快照等接口明确否认凭证后再清。
    final HomeSnapshot? snapshot = cached;
    if (snapshot != null && !snapshot.loggedIn) {
      home.hydrate(snapshot);
    }
  }

  /// 页面上的重试：取消后台倒计时并立即确认，不等退避间隔。
  Future<void> retry() {
    if (_disposed) {
      return Future<void>.value();
    }
    _cancelRetry();
    _retryIndex = 0;
    return _attemptOnce();
  }

  Future<void> _attemptOnce() {
    final Future<void>? active = _active;
    if (active != null) {
      return active;
    }
    // 返回并保存派生 Future，任何异常都在 _attempt 内消化，后台重试不会漏处理。
    late final Future<void> tracked;
    tracked = _attempt().whenComplete(() {
      if (identical(_active, tracked)) {
        _active = null;
      }
    });
    _active = tracked;
    return tracked;
  }

  Future<void> _attempt() async {
    try {
      await session.restore();
    } catch (error) {
      debugPrint('登录态确认异常：$error');
      if (!_disposed && session.hasLocalLogin) {
        _scheduleRetry();
      }
      return;
    }
    if (_disposed) {
      return;
    }
    switch (session.restoreState) {
      case SessionRestoreState.authenticated:
      case SessionRestoreState.guest:
        _cancelRetry();
        _retryIndex = 0;
        _retryPending = false;
        // 已确认身份：把待确认预览转为正式内容，或清掉不匹配/已失效的登录快照。
        home.hydrate(cached);
        home.load();
        loadProfile();
        loadFollow();
      case SessionRestoreState.failed:
        if (session.authUncertain) {
          // 保留预览、cookie 与磁盘快照，不给待确认的账号发游客请求或写盘。
          _scheduleRetry();
        } else {
          // 请求没成功但本地本就没有凭证：只是游客数据拉取失败，按游客重试加载即可。
          _cancelRetry();
          _retryPending = false;
          home.hydrate(cached);
          home.load();
          loadProfile();
          loadFollow();
        }
      case SessionRestoreState.restoring:
        break;
    }
  }

  void _scheduleRetry() {
    if (_disposed || retryDelays.isEmpty || _retryTimer != null) {
      return;
    }
    if (_paused) {
      // 后台不建计时器：只记下「回前台要补一次」，避免闹钟按时唤醒。
      _retryPending = true;
      return;
    }
    final int index = _retryIndex < retryDelays.length
        ? _retryIndex
        : retryDelays.length - 1;
    _retryIndex++;
    _retryTimer = Timer(retryDelays[index], () {
      _retryTimer = null;
      if (_disposed) {
        return;
      }
      if (_paused) {
        _retryPending = true;
        return;
      }
      unawaited(_attemptOnce());
    });
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// 扫码成功或登出已经给出新身份，旧的启动退避不能再在后台发确认请求。
  void _onSessionChanged() {
    if (!_disposed && session.restoreState != SessionRestoreState.failed) {
      _cancelRetry();
      _retryPending = false;
    }
  }

  /// 应用退到后台：取消待发的重试计时器，等回到前台再补。
  /// 在途的那一次请求不强行打断，回来后看到 authUncertain 再按退避继续。
  void pauseForBackground() {
    if (_disposed || _paused) {
      return;
    }
    _paused = true;
    if (_retryTimer != null) {
      _cancelRetry();
      _retryPending = true;
    }
  }

  /// 回到前台：后台期间欠下的那次确认立即补一次，避免再等一个 30 秒退避。
  void resumeFromForeground() {
    if (_disposed || !_paused) {
      return;
    }
    _paused = false;
    if (_retryPending) {
      _retryPending = false;
      unawaited(_attemptOnce());
    }
  }

  /// 应用根页面与进程同寿命；测试结束时主动收掉倒计时，回调不指向已销毁对象。
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _paused = false;
    _retryPending = false;
    _cancelRetry();
    session.removeListener(_onSessionChanged);
    if (identical(session.onRetryRestore, retry)) {
      session.onRetryRestore = null;
    }
  }
}
