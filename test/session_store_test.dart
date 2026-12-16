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

  test('恢复失败不抛，按未登录处理', () async {
    final _FakeRepo repo = _FakeRepo();
    repo.onAccount = () async => const Err<UserProfile?>(AppError('未登录'));
    final SessionStore store = SessionStore(repo, ApiClient());

    await store.restore();

    expect(store.loggedIn, isFalse);
    expect(store.restoring, isFalse);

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
}
