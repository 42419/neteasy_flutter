import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

/// 取回内嵌后端的实际监听端口，并在后端不可用时把它拉起来。
///
/// Android 上后端监听**系统分配的空闲端口**（见
/// `android/app/src/main/kotlin/top/yunov/neteasy/bridge/BackendLauncher.kt`），
/// 拼 baseUrl 之前必须问原生侧一次；桌面调试与单元测试没有内嵌后端，
/// 直接用 [AppConstants.backendFallbackPort]。
///
/// 端口在一次进程生命周期内不变（后端只活在进程里），所以解析结果缓存下来，
/// 多次调用只发一次 MethodChannel 消息。缓存失效只有一种情况：请求连不上后端，
/// 由 [onUnavailable] 丢掉缓存并重启一次（JNI 幂等，还活着就还是同一个端口）。
class BackendLauncher {
  BackendLauncher._();

  /// 与 `MainActivity.kt` 的 `BACKEND_CHANNEL` 必须一致。
  static const MethodChannel _channel = MethodChannel(
    'top.yunov.neteasy_flutter/backend',
  );

  /// Dart 侧可能比原生侧注册好 channel 更早，错过一次就退避重试；合计约 0.6 秒。
  static const List<Duration> _retryDelays = <Duration>[
    Duration(milliseconds: 50),
    Duration(milliseconds: 150),
    Duration(milliseconds: 400),
  ];

  /// 重启后仍然拿不到真实端口时的续试间隔。
  static const List<Duration> _autoRetryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  /// 原生侧要等端口绑定完成才回复，超时按启动失败处理（后端绑定通常只要几毫秒）。
  static const Duration _callTimeout = Duration(seconds: 8);

  /// 播放前探活：连不上就认为后端已经没了，走重启。
  static const Duration _probeTimeout = Duration(milliseconds: 500);

  static Future<String>? _baseUrl;
  static Future<String>? _restarting;
  static Timer? _autoRetryTimer;
  static int _autoRetryAttempt = 0;
  static int _port = 0;

  /// 只有 Android 有内嵌后端，桌面与测试环境不该去碰 MethodChannel。
  static bool get _needsNativePort =>
      defaultTargetPlatform == TargetPlatform.android;

  /// 最近一次解析到的端口；还没解析成功时为 0。
  static int get port => _port;

  /// 后端基址，形如 `http://127.0.0.1:41234`。多次调用共用一个解析结果。
  static Future<String> baseUrl() =>
      _baseUrl ??= _resolvePort().then(_applyPort);

  /// 提前开始解析（`main` 里调一次），省掉首个请求前的那段等待。
  static void warmUp() {
    unawaited(baseUrl());
  }

  /// 播放前探一下端口。
  ///
  /// 冷启动、系统回收后重建都可能出现「缓存了端口但没人监听」，先连接一次（500ms），
  /// 不通就重启；正常情况下只是一次本地握手，不会影响切歌速度。
  static Future<void> ensureReachable() async {
    if (!_needsNativePort) {
      return;
    }
    final int port = _port;
    if (port > 0) {
      try {
        final Socket socket = await Socket.connect(
          '127.0.0.1',
          port,
          timeout: _probeTimeout,
        );
        await socket.close();
        return;
      } catch (_) {
        // 端口没人监听：往下重启
      }
    }
    await _restartQuietly();
  }

  /// 请求连不上后端时调用：丢掉缓存的端口并立刻重启一次。
  ///
  /// JNI 启动是幂等的——后端还活着时只会返回同一个端口，代价是一次 MethodChannel 往返；
  /// 真的挂了才会重新 bind，端口随之变化，缓存换的是新的。
  static void onUnavailable() {
    if (!_needsNativePort) {
      return;
    }
    unawaited(_restartQuietly());
  }

  /// 重新问一次端口并刷新缓存；进行中的重启会复用同一个 Future。
  static Future<String> restart() {
    final Future<String>? pending = _restarting;
    if (pending != null) {
      return pending;
    }
    final Future<String> future = _resolvePort().then((int port) {
      final String url = _applyPort(port);
      if (_needsNativePort && port == AppConstants.backendFallbackPort) {
        // 没拿到真实端口（原生侧起不来）：按退避继续试，不要让 App 一直对着 19800
        _scheduleAutoRetry();
      } else {
        _autoRetryAttempt = 0;
        _autoRetryTimer?.cancel();
        _autoRetryTimer = null;
      }
      return url;
    });
    _restarting = future;
    _baseUrl = future;
    return future.whenComplete(() {
      if (identical(_restarting, future)) {
        _restarting = null;
      }
    });
  }

  static Future<void> _restartQuietly() async {
    try {
      await restart();
    } catch (error) {
      debugPrint('重启本地后端失败：$error');
      _scheduleAutoRetry();
    }
  }

  static void _scheduleAutoRetry() {
    if (_autoRetryTimer != null) {
      return;
    }
    final Duration delay = _autoRetryDelays[_autoRetryAttempt];
    if (_autoRetryAttempt < _autoRetryDelays.length - 1) {
      _autoRetryAttempt++;
    }
    debugPrint('本地后端不可用，${delay.inSeconds} 秒后重试');
    _autoRetryTimer = Timer(delay, () {
      _autoRetryTimer = null;
      unawaited(_restartQuietly());
    });
  }

  static String _applyPort(int port) {
    _port = port;
    return 'http://127.0.0.1:$port';
  }

  static Future<int> _resolvePort() async {
    if (!_needsNativePort) {
      return AppConstants.backendFallbackPort;
    }
    try {
      for (int attempt = 0; attempt <= _retryDelays.length; attempt++) {
        try {
          final int? port = await _channel
              .invokeMethod<int>('startServer')
              .timeout(_callTimeout);
          if (port != null && port > 0) {
            return port;
          }
        } on MissingPluginException {
          // 原生侧还没注册好，退避后再试
        } on TimeoutException {
          debugPrint('等待本地后端端口超时');
          break;
        } on PlatformException catch (error) {
          // 原生侧确实起不来（例如 .so 加载失败），重试没有意义
          debugPrint('本地后端启动失败：${error.message}');
          break;
        }
        if (attempt < _retryDelays.length) {
          await Future<void>.delayed(_retryDelays[attempt]);
        }
      }
    } catch (error) {
      // 兜底：解析失败只该退到默认端口，不能把异常抛给首屏
      debugPrint('解析后端端口失败：$error');
    }
    debugPrint('未取到本地后端端口，回落到 ${AppConstants.backendFallbackPort}');
    return AppConstants.backendFallbackPort;
  }

  /// 仅供测试：清掉缓存的解析结果与重试状态。
  @visibleForTesting
  static void resetForTest() {
    _baseUrl = null;
    _restarting = null;
    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;
    _autoRetryAttempt = 0;
    _port = 0;
  }
}
