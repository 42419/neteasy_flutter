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

  int qrImageCalls = 0;

  @override
  Future<Result<UserProfile?>> accountProfile() => onAccount();

  @override
  Future<Result<String>> qrKey() async => const Err<String>(AppError('key 失败'));

  @override
  Future<Result<String>> qrImage(String key) async {
    qrImageCalls++;
    return const Err<String>(AppError('不该走到这里'));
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
}
