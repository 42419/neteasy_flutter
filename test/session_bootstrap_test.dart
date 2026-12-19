import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/api_client.dart';
import 'package:neteasy_flutter/api/home_snapshot_store.dart';
import 'package:neteasy_flutter/api/mapper/snapshot_mapper.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/home_store.dart';
import 'package:neteasy_flutter/stores/session_bootstrap.dart';
import 'package:neteasy_flutter/stores/session_store.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/home_block.dart';
import 'package:neteasy_flutter/viewmodels/home_entry.dart';
import 'package:neteasy_flutter/viewmodels/home_snapshot.dart';
import 'package:neteasy_flutter/viewmodels/playlist.dart';
import 'package:neteasy_flutter/viewmodels/rank.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';

HomeBlock _block(String title) => HomeBlock(
  blockCode: HomeBlock.playlistRcmd,
  showType: 'HOMEPAGE_SLIDE_PLAYLIST',
  title: title,
  subtitle: '',
  hasMore: false,
  creatives: const <HomeCreative>[],
);

HomeSnapshot _loginSnapshot({int uid = 1, String title = '旧区块'}) =>
    HomeSnapshot(
      loggedIn: true,
      uid: uid,
      nickname: '旧账号',
      dailyCover: '旧封面',
      entries: <HomeEntry>[
        const HomeEntry(
          id: '旧入口',
          title: '旧入口',
          subtitle: '',
          imageUrl: '',
          action: '',
        ),
      ],
      blocks: <HomeBlock>[_block(title)],
      ranks: <Rank>[Rank(id: 9, name: '旧榜单', coverUrl: '')],
      myPlaylists: <Playlist>[const Playlist(id: 9, name: '旧歌单', coverUrl: '')],
    );

HomeSnapshot _guestSnapshot() => HomeSnapshot(
  loggedIn: false,
  uid: null,
  nickname: '',
  dailyCover: '',
  entries: const <HomeEntry>[],
  blocks: <HomeBlock>[_block('游客旧区块')],
  ranks: const <Rank>[],
  myPlaylists: const <Playlist>[],
);

Future<void> _waitUntil(
  bool Function() done, {
  required String reason,
  Duration timeout = const Duration(seconds: 4),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等待超时：$reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

HomeSnapshot? _readSnapshot(File file) {
  try {
    if (!file.existsSync()) {
      return null;
    }
    return snapshotFromJson(jsonDecode(file.readAsStringSync()));
  } catch (_) {
    // 写入用临时文件 rename，撞上切换瞬间就下一轮再读；这里从不并发删除文件。
    return null;
  }
}

class _SessionRepo extends Fake implements NcmRepository {
  Future<Result<UserProfile?>> Function() onAccount = () async =>
      const Ok<UserProfile?>(UserProfile(uid: 1, nickname: '新昵称'));
  int accountCalls = 0;

  @override
  Future<Result<UserProfile?>> accountProfile() {
    accountCalls++;
    return onAccount();
  }
}

class _HomeRepo extends Fake implements NcmRepository {
  Future<Result<List<HomeBlock>>> Function() onBlocks = () async =>
      Ok<List<HomeBlock>>(<HomeBlock>[_block('网络区块')]);
  Future<Result<List<HomeEntry>>> Function() onEntries = () async =>
      Ok<List<HomeEntry>>(<HomeEntry>[
        const HomeEntry(
          id: '网络入口',
          title: '网络入口',
          subtitle: '',
          imageUrl: '',
          action: '',
        ),
      ]);
  final List<int> mineUids = <int>[];
  int homeBlocksCalls = 0;

  @override
  Future<Result<List<HomeBlock>>> homeBlocks({bool refresh = false}) {
    homeBlocksCalls++;
    return onBlocks();
  }

  @override
  Future<Result<List<HomeEntry>>> homeEntries() => onEntries();

  @override
  Future<Result<List<Rank>>> toplists({int limit = 10}) async =>
      Ok<List<Rank>>(<Rank>[Rank(id: 1, name: '网络榜单', coverUrl: '')]);

  @override
  Future<Result<List<String>>> toplistTrackNames(
    int id, {
    int limit = 3,
  }) async => const Ok<List<String>>(<String>['歌曲']);

  @override
  Future<Result<List<Playlist>>> userPlaylists(
    int uid, {
    int limit = 30,
  }) async {
    mineUids.add(uid);
    return Ok<List<Playlist>>(<Playlist>[
      const Playlist(id: 11, name: '网络歌单', coverUrl: ''),
    ]);
  }
}

class _Harness {
  _Harness({
    required this.dir,
    required this.sessionRepo,
    required this.homeRepo,
    required this.session,
    required this.home,
    required this.snapshots,
    required this.cached,
    required this.retryDelays,
  });

  static Future<_Harness> create({
    required bool hasCookie,
    HomeSnapshot? cached,
    List<Duration> retryDelays = const <Duration>[Duration(minutes: 5)],
  }) async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'neteasy_bootstrap_',
    );
    final ApiClient api = ApiClient(
      initialCookies: hasCookie
          ? const <String, String>{'MUSIC_U': 'token'}
          : const <String, String>{},
    );
    final _SessionRepo sessionRepo = _SessionRepo();
    final _HomeRepo homeRepo = _HomeRepo();
    final SessionStore session = SessionStore(sessionRepo, api);
    final HomeSnapshotStore snapshots = HomeSnapshotStore(
      directory: () async => dir,
    );
    final HomeStore home = HomeStore(
      homeRepo,
      uidProvider: () => session.uid,
      nicknameProvider: () => session.profile?.nickname,
      snapshotStore: snapshots,
    );
    final _Harness harness = _Harness(
      dir: dir,
      sessionRepo: sessionRepo,
      homeRepo: homeRepo,
      session: session,
      home: home,
      snapshots: snapshots,
      cached: cached,
      retryDelays: retryDelays,
    );
    if (cached != null) {
      await snapshots.save(cached);
    }
    harness._api = api;
    harness.bootstrap = SessionBootstrap(
      session: session,
      home: home,
      cached: cached,
      loadProfile: () => harness.profileLoads++,
      loadFollow: () => harness.followLoads++,
      retryDelays: retryDelays,
    );
    return harness;
  }

  final Directory dir;
  final _SessionRepo sessionRepo;
  final _HomeRepo homeRepo;
  final SessionStore session;
  final HomeStore home;
  final HomeSnapshotStore snapshots;
  final HomeSnapshot? cached;
  final List<Duration> retryDelays;
  late final SessionBootstrap bootstrap;
  ApiClient get api => _api!;
  ApiClient? _api;
  int profileLoads = 0;
  int followLoads = 0;

  File get snapshotFile =>
      File('${dir.path}${Platform.pathSeparator}${HomeSnapshotStore.fileName}');

  HomeSnapshot? readSnapshot() => _readSnapshot(snapshotFile);

  Future<void> dispose() async {
    bootstrap.dispose();
    home.dispose();
    session.dispose();
    await snapshots.clear();
    await dir.delete(recursive: true);
  }
}

void main() {
  test('有凭证但恢复失败：保留账号快照与 cookie，禁网络写盘，重试成功后转正并刷新', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('网络不可用'));

      await h.bootstrap.start();

      expect(h.sessionRepo.accountCalls, 1);
      expect(h.session.restoreState, SessionRestoreState.failed);
      expect(h.session.authUncertain, isTrue);
      expect(h.session.restoreError, '网络不可用');
      expect(h.session.hasLocalLogin, isTrue);
      expect(h.home.identityUnverified, isTrue);
      expect(h.home.blocks.single.title, '旧区块');
      expect(h.home.entries.single.title, '旧入口');
      expect(h.home.loading, isFalse);
      expect(h.homeRepo.homeBlocksCalls, 0);
      expect(h.homeRepo.mineUids, isEmpty);
      expect(h.profileLoads, 0);
      expect(h.followLoads, 0);
      final HomeSnapshot? onDisk = h.readSnapshot();
      expect(onDisk?.loggedIn, isTrue);
      expect(onDisk?.uid, 1);
      expect(onDisk?.blocks.single.title, '旧区块');

      // 页面下拉刷新也不能绕过待确认保护；展示保持不变，没有游客快照写回磁盘。
      await h.home.load();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.homeRepo.homeBlocksCalls, 0);
      expect(h.home.identityUnverified, isTrue);
      expect(h.home.blocks.single.title, '旧区块');
      expect(h.readSnapshot()?.uid, 1);

      h.sessionRepo.onAccount = () async =>
          const Ok<UserProfile?>(UserProfile(uid: 1, nickname: '新昵称'));
      await h.bootstrap.retry();

      expect(h.sessionRepo.accountCalls, 2);
      expect(h.session.restoreState, SessionRestoreState.authenticated);
      expect(h.session.uid, 1);
      expect(h.home.identityUnverified, isFalse);
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      await _waitUntil(
        () =>
            h.homeRepo.homeBlocksCalls == 1 &&
            h.home.blocks.single.title == '网络区块',
        reason: '确认同账号后刷新首页',
      );
      expect(h.home.blocks.single.title, '网络区块');
      expect(h.home.entries.single.title, '网络入口');
      expect(h.homeRepo.mineUids, <int>[1]);
      expect(h.home.identityUnverified, isFalse);
      await _waitUntil(
        () =>
            h.readSnapshot()?.uid == 1 &&
            h.readSnapshot()?.blocks.first.title == '网络区块',
        reason: '确认后写回该账号的新快照',
      );
      expect(h.api.loggedIn, isTrue);
    } finally {
      await h.dispose();
    }
  });

  test('明确否认凭证：清 cookie 与旧登录快照，按游客重拉并落游客快照', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('暂时失败'));
      await h.bootstrap.start();
      expect(h.home.blocks.single.title, '旧区块');

      h.sessionRepo.onAccount = () async => const Ok<UserProfile?>(null);
      await h.bootstrap.retry();

      expect(h.session.restoreState, SessionRestoreState.guest);
      expect(h.session.loggedIn, isFalse);
      expect(h.session.hasLocalLogin, isFalse);
      expect(h.api.loggedIn, isFalse);
      expect(h.home.identityUnverified, isFalse);
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      await _waitUntil(
        () => h.homeRepo.homeBlocksCalls == 1 && h.home.blocks.isNotEmpty,
        reason: '确认失效后按游客刷新',
      );
      expect(h.home.blocks.single.title, '网络区块');
      expect(h.home.entries, isEmpty);
      expect(h.home.myPlaylists, isEmpty);
      expect(h.homeRepo.mineUids, isEmpty);
      await _waitUntil(() {
        final HomeSnapshot? disk = h.readSnapshot();
        return disk != null && !disk.loggedIn && disk.uid == null;
      }, reason: '旧账号快照不能留下，最终是游客快照');
      final HomeSnapshot disk = h.readSnapshot()!;
      expect(disk.loggedIn, isFalse);
      expect(disk.uid, isNull);
      expect(disk.entries, isEmpty);
    } finally {
      await h.dispose();
    }
  });

  test('确认后是另一账号：旧预览立即清掉，数据与磁盘都属于新 uid', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('暂时失败'));
      await h.bootstrap.start();
      expect(h.home.blocks.single.title, '旧区块');

      h.sessionRepo.onAccount = () async =>
          const Ok<UserProfile?>(UserProfile(uid: 77, nickname: '另一人'));
      await h.bootstrap.retry();

      expect(h.session.uid, 77);
      expect(h.home.identityUnverified, isFalse);
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      await _waitUntil(
        () => h.homeRepo.homeBlocksCalls == 1 && h.home.blocks.isNotEmpty,
        reason: '新账号重新拉首页',
      );
      expect(h.homeRepo.mineUids, <int>[77]);
      expect(h.home.uid, 77);
      expect(h.home.nickname, '另一人');
      expect(h.home.blocks.single.title, '网络区块');
      expect(h.home.entries.single.title, '网络入口');
      await _waitUntil(() => h.readSnapshot()?.uid == 77, reason: '新账号快照落盘');
      final HomeSnapshot disk = h.readSnapshot()!;
      expect(disk.loggedIn, isTrue);
      expect(disk.uid, 77);
      expect(disk.nickname, '另一人');
    } finally {
      await h.dispose();
    }
  });

  test('后台按退避自动重试，成功后停止；手动重试与前一次在途请求去重', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
      retryDelays: const <Duration>[
        Duration(milliseconds: 20),
        Duration(milliseconds: 20),
      ],
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('暂时失败'));
      await h.bootstrap.start();
      expect(h.sessionRepo.accountCalls, 1);
      expect(h.session.restoreFailed, isTrue);
      expect(h.home.blocks.single.title, '旧区块');

      h.sessionRepo.onAccount = () async =>
          const Ok<UserProfile?>(UserProfile(uid: 1, nickname: '新昵称'));
      await _waitUntil(
        () =>
            h.session.restoreState == SessionRestoreState.authenticated &&
            h.sessionRepo.accountCalls == 2,
        reason: '定时器到点自动确认身份',
      );
      await _waitUntil(
        () => h.home.blocks.single.title == '网络区块',
        reason: '自动确认后刷新首页',
      );
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      // 成功已取消倒计时，不应再有任何后台请求。
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(h.sessionRepo.accountCalls, 2);
      await _waitUntil(
        () => h.readSnapshot()?.blocks.first.title == '网络区块',
        reason: '自动确认后的新快照落盘完成',
      );
    } finally {
      await h.dispose();
    }
  });

  test('手动重试合并并发点击，确认后只刷新一次', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('暂时失败'));
      await h.bootstrap.start();
      expect(h.session.restoreFailed, isTrue);
      expect(h.sessionRepo.accountCalls, 1);

      // 网络恢复前连续点两次重试：只发一次确认请求，两个调用等同一个 Future。
      final Completer<Result<UserProfile?>> gate =
          Completer<Result<UserProfile?>>();
      h.sessionRepo.onAccount = () => gate.future;
      final Future<void> first = h.bootstrap.retry();
      await Future<void>.microtask(() {});
      final Future<void> second = h.bootstrap.retry();
      expect(identical(first, second), isTrue);
      expect(h.sessionRepo.accountCalls, 2);
      gate.complete(
        const Ok<UserProfile?>(UserProfile(uid: 1, nickname: '新昵称')),
      );
      await first;
      await second;
      expect(h.sessionRepo.accountCalls, 2);
      expect(h.session.restoreState, SessionRestoreState.authenticated);
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      await _waitUntil(
        () =>
            h.homeRepo.homeBlocksCalls == 1 &&
            h.home.blocks.single.title == '网络区块',
        reason: '确认后只刷新一次首页',
      );
      await _waitUntil(
        () => h.readSnapshot()?.blocks.first.title == '网络区块',
        reason: '确认后的快照落盘',
      );
      expect(h.homeRepo.homeBlocksCalls, 1);
    } finally {
      await h.dispose();
    }
  });

  test('没有本地凭证时即使接口失败也只按游客加载，不进入 ERROR/退避循环', () async {
    final _Harness h = await _Harness.create(
      hasCookie: false,
      cached: _guestSnapshot(),
      retryDelays: const <Duration>[Duration(milliseconds: 20)],
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('游客初始化失败'));
      await h.bootstrap.start();
      await _waitUntil(
        () =>
            h.homeRepo.homeBlocksCalls == 1 &&
            h.home.blocks.single.title == '网络区块',
        reason: '没有凭证时回落游客刷新',
      );
      expect(h.session.restoreState, SessionRestoreState.failed);
      expect(h.session.authUncertain, isFalse);
      expect(h.session.loggedIn, isFalse);
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      expect(h.home.entries, isEmpty);
      await _waitUntil(() {
        final HomeSnapshot? disk = h.readSnapshot();
        return disk != null &&
            !disk.loggedIn &&
            disk.blocks.single.title == '网络区块';
      }, reason: '游客首页落盘完成');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(h.sessionRepo.accountCalls, 1, reason: '无凭证的游客失败不能无限重试');
    } finally {
      await h.dispose();
    }
  });

  test('退到后台停掉重试计时，回前台立即补一次，成功就收手', () async {
    final _Harness h = await _Harness.create(
      hasCookie: true,
      cached: _loginSnapshot(),
      retryDelays: const <Duration>[Duration(milliseconds: 30)],
    );
    try {
      h.sessionRepo.onAccount = () async =>
          const Err<UserProfile?>(AppError('暂时失败'));
      await h.bootstrap.start();
      expect(h.sessionRepo.accountCalls, 1);

      h.bootstrap.pauseForBackground();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(h.sessionRepo.accountCalls, 1, reason: '后台期间不能按退避定时器继续唤醒请求');

      h.sessionRepo.onAccount = () async =>
          const Ok<UserProfile?>(UserProfile(uid: 1, nickname: '新昵称'));
      h.bootstrap.resumeFromForeground();
      await _waitUntil(
        () =>
            h.session.restoreState == SessionRestoreState.authenticated &&
            h.sessionRepo.accountCalls == 2,
        reason: '回前台立即补一次确认',
      );
      expect(h.profileLoads, 1);
      expect(h.followLoads, 1);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(h.sessionRepo.accountCalls, 2, reason: '成功后不再有后台请求');
    } finally {
      await h.dispose();
    }
  });
}
