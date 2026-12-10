import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/backend_launcher.dart';
import 'package:neteasy_flutter/constants/app_constants.dart';

/// 验证端口解析契约：
/// - 非 Android 走默认端口，完全不碰 MethodChannel
/// - Android 取原生侧回传的端口并缓存，不重复发消息
/// - 原生侧还没注册好时退避重试；始终拿不到就回落到默认端口，不抛异常
const MethodChannel _channel = MethodChannel(
  'top.yunov.neteasy_flutter/backend',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> calls = <MethodCall>[];

  void mockHandler(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (MethodCall call) {
          calls.add(call);
          return handler(call);
        });
  }

  setUp(() {
    calls.clear();
    BackendLauncher.resetForTest();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('非 Android 直接用默认端口，不发 MethodChannel 消息', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    mockHandler((MethodCall call) async => 40000);

    final String baseUrl = await BackendLauncher.baseUrl();

    expect(baseUrl, 'http://127.0.0.1:${AppConstants.backendFallbackPort}');
    expect(BackendLauncher.port, AppConstants.backendFallbackPort);
    expect(calls, isEmpty);
  });

  test('Android 取回系统分配的端口，并且只解析一次', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    mockHandler((MethodCall call) async {
      expect(call.method, 'startServer');
      return 41234;
    });

    final String first = await BackendLauncher.baseUrl();
    final String second = await BackendLauncher.baseUrl();

    expect(first, 'http://127.0.0.1:41234');
    expect(second, first);
    expect(BackendLauncher.port, 41234);
    expect(calls, hasLength(1), reason: '端口一次进程生命周期内不变');
  });

  test('原生侧还没注册好时退避重试，拿到端口即返回', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    int attempt = 0;
    mockHandler((MethodCall call) async {
      attempt++;
      if (attempt == 1) {
        throw MissingPluginException();
      }
      return 30001;
    });

    expect(await BackendLauncher.baseUrl(), 'http://127.0.0.1:30001');
    expect(calls, hasLength(2));
  });

  test('始终拿不到端口时回落到默认端口', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    mockHandler((MethodCall call) async => null);

    expect(
      await BackendLauncher.baseUrl(),
      'http://127.0.0.1:${AppConstants.backendFallbackPort}',
    );
    expect(BackendLauncher.port, AppConstants.backendFallbackPort);
  });

  test('restart 重新解析端口，缓存随之更新', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    int port = 40001;
    mockHandler((MethodCall call) async => port);

    expect(await BackendLauncher.baseUrl(), 'http://127.0.0.1:40001');

    // 后端被重启后换了端口
    port = 40002;
    expect(await BackendLauncher.restart(), 'http://127.0.0.1:40002');
    expect(BackendLauncher.port, 40002);
    expect(await BackendLauncher.baseUrl(), 'http://127.0.0.1:40002');
    expect(calls, hasLength(2));
  });

  test('非 Android 的 ensureReachable 是空操作', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    mockHandler((MethodCall call) async => 40000);

    await BackendLauncher.ensureReachable();

    expect(calls, isEmpty);
    expect(BackendLauncher.port, 0);
  });
}
