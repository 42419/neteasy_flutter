import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

/// 取回内嵌后端的实际监听端口。
///
/// Android 上后端监听**系统分配的空闲端口**（见
/// `android/app/src/main/kotlin/top/yunov/neteasy/bridge/BackendLauncher.kt`），
/// 拼 baseUrl 之前必须问原生侧一次；桌面调试与单元测试没有内嵌后端，
/// 直接用 [AppConstants.backendFallbackPort]。
///
/// 端口在一次进程生命周期内不变（后端只活在进程里），所以解析结果缓存下来，
/// 多次调用只发一次 MethodChannel 消息。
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

  /// 原生侧要等端口绑定完成才回复，超时按启动失败处理（后端绑定通常只要几毫秒）。
  static const Duration _callTimeout = Duration(seconds: 8);

  static Future<String>? _baseUrl;
  static int _port = 0;

  /// 最近一次解析到的端口；还没解析成功时为 0。
  static int get port => _port;

  /// 后端基址，形如 `http://127.0.0.1:41234`。多次调用共用一个解析结果。
  static Future<String> baseUrl() {
    return _baseUrl ??= _resolvePort().then((int port) {
      _port = port;
      return 'http://127.0.0.1:$port';
    });
  }

  /// 提前开始解析（`main` 里调一次），省掉首个请求前的那段等待。
  static void warmUp() {
    unawaited(baseUrl());
  }

  static Future<int> _resolvePort() async {
    // 桌面 / 测试环境没有内嵌后端，也不该去碰 MethodChannel。
    if (defaultTargetPlatform != TargetPlatform.android) {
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

  /// 仅供测试：清掉缓存的解析结果。
  @visibleForTesting
  static void resetForTest() {
    _baseUrl = null;
    _port = 0;
  }
}
