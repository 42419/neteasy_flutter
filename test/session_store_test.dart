import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/login_qr.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';

/// 只实现会话用到的几个接口；其余成员交给 `Fake` 兜底（真调用会抛错）。
class _FakeRepo extends Fake implements NcmRepository {
  Future<Result<UserProfile?>> Function() onAccount = () async =>
      const Ok<UserProfile?>(UserProfile(uid: 42, nickname: '小满'));
  Future<Result<String>> Function() onKey = () async =>
      const Err<String>(AppError('key 失败'));
  Future<Result<String>> Function(String key) onImage = (String key) async =>
      const Err<String>(AppError('不该走到这里'));
  Future<Result<int>> Function(String key) onQrCheck = (String key) async =>
      const Ok<int>(801);

  int qrImageCalls = 0;

  @override
  Future<Result<UserProfile?>> accountProfile() => onAccount();

  @override
  Future<Result<String>> qrKey() => onKey();

  @override
  Future<Result<String>> qrImage(String key) {
    qrImageCalls++;
    return onImage(key);
  }

  @override
  Future<Result<int>> qrCheck(String key) => onQrCheck(key);
}

/// 轮询协程没有返回句柄，只能等状态落地；加超时免得回归时测试挂住。
Future<void> _waitUntil(bool Function() done, {required String reason}) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等待超时：$reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('冷启动恢复：拿到用户就是已登录，restoring 收尾', () async {
    final SessionStore store = SessionStore(_FakeRepo(), ApiClient());

    expect(store.loggedIn, isFalse);
    await store.restore();

    expect(store.loggedIn, isTrue);
    expect(store.uid, 42);
    expect(store.restoring, isFalse);

    store.dispose();
  });

  test('没有本地凭证时恢复失败按游客处理，不进入待确认态', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onAccount = () async => const Err<UserProfile?>(AppError('未登录'));
    final SessionStore store = SessionStore(repo, ApiClient());

    await store.restore();

    expect(store.loggedIn, isFalse);
    expect(store.restoring, isFalse);
    expect(store.restoreFailed, isTrue);
    expect(store.authUncertain, isFalse);
    expect(store.restoreError, '未登录');

    store.dispose();
  });

  test('登出：清掉身份、回到初始态并通知外部重拉数据', () async {
    final SessionStore store = SessionStore(_FakeRepo(), ApiClient());
    await store.restore();
    int loginChanged = 0;
    store.onLoginChanged = () => loginChanged++;

    await store.logout();

    expect(store.loggedIn, isFalse);
    expect(store.uid, isNull);
    expect(store.qrState, QrLoginState.idle);
    expect(loginChanged, 1, reason: '登出后首页要重新拉每日推荐');

    store.dispose();
  });

  test('二维码 key 拿不到：直接失败，不再请求图片', () async {
    final _FakeRepo repo = _FakeRepo();
    final SessionStore store = SessionStore(repo, ApiClient());

    await store.startQrLogin();

    expect(store.qrState, QrLoginState.failed);
    expect(store.qrError, 'key 失败');
    expect(repo.qrImageCalls, 0);

    store.dispose();
  });

  test('取消扫码回到初始态（不复用上次的二维码）', () async {
    final SessionStore store = SessionStore(_FakeRepo(), ApiClient());
    await store.startQrLogin();

    store.cancelQrLogin();

    expect(store.qrState, QrLoginState.idle);
    expect(store.qrError, isNull);
    expect(store.qrBytes, isNull);

    store.dispose();
  });

  test('二维码轮询退后台暂停请求，回前台继续', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onKey = () async => const Ok<String>('qr-key');
    repo.onImage = (String key) async =>
        const Ok<String>('data:image/png;base64,iVBORw0KGgo=');
    int checks = 0;
    repo.onQrCheck = (String key) async {
      checks++;
      return const Ok<int>(801);
    };
    final SessionStore store = SessionStore(
      repo,
      ApiClient(),
      pollInterval: const Duration(milliseconds: 5),
    );
    await store.startQrLogin();
    await _waitUntil(() => checks >= 1, reason: '前台先开始轮询');

    store.pauseBackground();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final int pausedChecks = checks;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(checks, pausedChecks, reason: '后台期间不应继续请求二维码状态');

    store.resumeForeground();
    await _waitUntil(() => checks > pausedChecks, reason: '回前台恢复轮询');
    store.cancelQrLogin();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    store.dispose();
  });

  test('扫码 803 但账号资料失败：进入可重试的失败态，不报成功也不触发登录回调', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onKey = () async => const Ok<String>('qr-key');
    repo.onImage = (String key) async =>
        const Ok<String>('data:image/png;base64,iVBORw0KGgo=');
    repo.onQrCheck = (String key) async => const Ok<int>(803);
    int mode = 0;
    repo.onAccount = () async {
      if (mode == 0) {
        throw StateError('资料解析异常');
      }
      if (mode == 1) {
        return const Err<UserProfile?>(AppError('资料接口失败'));
      }
      return const Ok<UserProfile?>(UserProfile(uid: 42, nickname: '小满'));
    };
    final SessionStore store = SessionStore(
      repo,
      ApiClient(),
      pollInterval: const Duration(milliseconds: 5),
    );
    int loginChanged = 0;
    store.onLoginChanged = () => loginChanged++;

    await store.startQrLogin();
    await _waitUntil(
      () =>
          store.qrState != QrLoginState.loading &&
          store.qrState != QrLoginState.waiting,
      reason: '803 后资料抛异常应结束在失败态',
    );
    expect(store.qrState, QrLoginState.failed);
    expect(store.qrError, contains('获取账号信息失败'));
    expect(store.loggedIn, isFalse);
    expect(store.uid, isNull);
    expect(loginChanged, 0);

    // 资料接口返回 Err 同样不能把状态写成成功
    mode = 1;
    await store.startQrLogin();
    await _waitUntil(
      () => store.qrState == QrLoginState.failed,
      reason: '803 后资料返回 Err 应停在失败态',
    );
    expect(store.qrError, contains('获取账号信息失败'));
    expect(store.loggedIn, isFalse);
    expect(loginChanged, 0);

    // 用户点刷新能重新扫码并真正登录成功，回调只发一次
    mode = 2;
    await store.startQrLogin();
    await _waitUntil(
      () => store.qrState == QrLoginState.success,
      reason: '重试登录成功',
    );
    expect(store.loggedIn, isTrue);
    expect(store.uid, 42);
    expect(store.qrError, isNull);
    expect(loginChanged, 1);
    store.dispose();
  });

  test('有本地凭证但接口失败：保留凭证与错误，重试成功后才确认身份', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onAccount = () async => const Err<UserProfile?>(AppError('网络不可用'));
    final ApiClient api = ApiClient(
      initialCookies: const <String, String>{'MUSIC_U': 'token'},
    );
    final SessionStore store = SessionStore(repo, api);

    await store.restore();

    expect(store.restoreState, SessionRestoreState.failed);
    expect(store.restoring, isFalse);
    expect(store.restoreFailed, isTrue);
    expect(store.authUncertain, isTrue);
    expect(store.restoreError, '网络不可用');
    expect(store.loggedIn, isFalse);
    expect(store.uid, isNull);
    expect(api.loggedIn, isTrue, reason: '请求失败不能把本地凭证清掉');

    repo.onAccount = () async =>
        const Ok<UserProfile?>(UserProfile(uid: 42, nickname: '小满'));
    await store.retryRestore();

    expect(store.restoreState, SessionRestoreState.authenticated);
    expect(store.restoring, isFalse);
    expect(store.restoreFailed, isFalse);
    expect(store.authUncertain, isFalse);
    expect(store.restoreError, isNull);
    expect(store.loggedIn, isTrue);
    expect(store.uid, 42);
    expect(api.loggedIn, isTrue);

    store.dispose();
  });

  test('恢复抛异常也归入待确认失败态，不把凭证丢掉', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onAccount = () async => throw StateError('解析异常');
    final ApiClient api = ApiClient(
      initialCookies: const <String, String>{'MUSIC_U': 'token'},
    );
    final SessionStore store = SessionStore(repo, api);

    await store.restore();

    expect(store.restoreFailed, isTrue);
    expect(store.authUncertain, isTrue);
    expect(store.restoreError, contains('检查网络'));
    expect(api.loggedIn, isTrue);

    store.dispose();
  });

  test('服务端明确返回未登录：归入游客并清除失效凭证', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onAccount = () async => const Ok<UserProfile?>(null);
    final ApiClient api = ApiClient(
      initialCookies: const <String, String>{'MUSIC_U': 'expired'},
    );
    final SessionStore store = SessionStore(repo, api);

    await store.restore();

    expect(store.restoreState, SessionRestoreState.guest);
    expect(store.restoreFailed, isFalse);
    expect(store.authUncertain, isFalse);
    expect(store.loggedIn, isFalse);
    expect(api.loggedIn, isFalse, reason: '服务端否认凭证后不能再携带它请求');
    expect(api.cookies.containsKey('MUSIC_U'), isFalse);

    store.dispose();
  });

  test('恢复请求返回前已经登出：迟到结果不能再把会话写成已登录', () async {
    final _FakeRepo repo = _FakeRepo();
    final Completer<Result<UserProfile?>> gate =
        Completer<Result<UserProfile?>>();
    repo.onAccount = () => gate.future;
    final ApiClient api = ApiClient(
      initialCookies: const <String, String>{'MUSIC_U': 'token'},
    );
    final SessionStore store = SessionStore(repo, api);

    final Future<void> restoring = store.restore();
    await Future<void>.microtask(() {});
    await store.logout();
    gate.complete(const Ok<UserProfile?>(UserProfile(uid: 42, nickname: '小满')));
    await restoring;

    expect(store.restoreState, SessionRestoreState.guest);
    expect(store.loggedIn, isFalse);
    expect(store.profile, isNull);
    expect(api.loggedIn, isFalse);

    store.dispose();
  });
}
