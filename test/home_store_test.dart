import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/home_snapshot_store.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/home_store.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/home_block.dart';
import 'package:neteasy_flutter/viewmodels/home_entry.dart';
import 'package:neteasy_flutter/viewmodels/home_snapshot.dart';
import 'package:neteasy_flutter/viewmodels/playlist.dart';
import 'package:neteasy_flutter/viewmodels/rank.dart';

HomeBlock _block(String title) => HomeBlock(
  blockCode: HomeBlock.playlistRcmd,
  showType: 'HOMEPAGE_SLIDE_PLAYLIST',
  title: title,
  subtitle: '',
  hasMore: false,
  creatives: const <HomeCreative>[],
);

HomeEntry _entry(String title) =>
    HomeEntry(id: title, title: title, subtitle: '', imageUrl: '', action: '');

Rank _rank(int id, String name) => Rank(id: id, name: name, coverUrl: '');
Playlist _playlist(int id, String name) =>
    Playlist(id: id, name: name, coverUrl: '');

HomeSnapshot _snapshot({required int uid, String nickname = '旧账号'}) =>
    HomeSnapshot(
      loggedIn: true,
      uid: uid,
      nickname: nickname,
      dailyCover: '旧封面',
      entries: <HomeEntry>[_entry('旧入口')],
      blocks: <HomeBlock>[_block('旧区块')],
      ranks: <Rank>[_rank(9, '旧榜单')],
      myPlaylists: <Playlist>[_playlist(9, '旧歌单')],
    );

/// 快照写入与清盘都是 unawaited，测试轮询文件是否存在直到完成或超时。
/// 只看 existsSync，不并发读文件：Windows 上读句柄会让正在执行的删除偶发失败。
Future<void> _waitForFile(
  File file, {
  required bool present,
  required String reason,
}) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 2));
  while (file.existsSync() != present) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等待超时：$reason');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _FakeRepo extends Fake implements NcmRepository {
  Future<Result<List<HomeBlock>>> Function() onBlocks = () async =>
      Ok<List<HomeBlock>>(<HomeBlock>[_block('网络区块')]);
  Future<Result<List<HomeEntry>>> Function() onEntries = () async =>
      Ok<List<HomeEntry>>(<HomeEntry>[_entry('网络入口')]);
  Future<Result<List<Rank>>> Function() onToplists = () async =>
      Ok<List<Rank>>(<Rank>[_rank(1, '网络榜单')]);
  Future<Result<List<String>>> Function(int id) onNames = (int id) async =>
      Ok<List<String>>(<String>['第一首', '第二首', '第三首']);
  Future<Result<List<Playlist>>> Function(int uid) onMine = (int uid) async =>
      Ok<List<Playlist>>(<Playlist>[_playlist(11, '网络歌单')]);
  final List<int> mineUids = <int>[];

  @override
  Future<Result<List<HomeBlock>>> homeBlocks({bool refresh = false}) =>
      onBlocks();

  @override
  Future<Result<List<HomeEntry>>> homeEntries() => onEntries();

  @override
  Future<Result<List<Rank>>> toplists({int limit = 10}) => onToplists();

  @override
  Future<Result<List<String>>> toplistTrackNames(int id, {int limit = 3}) =>
      onNames(id);

  @override
  Future<Result<List<Playlist>>> userPlaylists(int uid, {int limit = 30}) {
    mineUids.add(uid);
    return onMine(uid);
  }
}

void main() {
  group('账号隔离', () {
    test('hydrate 只接受同一身份的快照；换号或游客不铺旧账号内容', () async {
      int? uid = 2;
      final _FakeRepo repo = _FakeRepo();
      final HomeStore store = HomeStore(repo, uidProvider: () => uid);
      final HomeSnapshot snapshot = _snapshot(uid: 1);

      store.hydrate(snapshot);
      expect(store.blocks, isEmpty, reason: '快照属于账号 1，不能铺给账号 2');
      expect(store.ranks, isEmpty);
      expect(store.uid, isNull);
      expect(store.loading, isTrue);

      uid = null;
      store.hydrate(snapshot);
      expect(store.blocks, isEmpty, reason: '已登录账号的快照也不能铺给游客');
      expect(store.entries, isEmpty);
      expect(store.loading, isTrue);

      uid = 1;
      store.hydrate(snapshot);
      expect(store.blocks.single.title, '旧区块');
      expect(store.entries.single.title, '旧入口');
      expect(store.ranks.single.name, '旧榜单');
      expect(store.myPlaylists.single.name, '旧歌单');
      expect(store.dailyCover, '旧封面');
      expect(store.nickname, '旧账号');
      expect(store.uid, 1);
      expect(store.loggedIn, isTrue);
      expect(store.loading, isFalse);
      store.dispose();
    });
    test('换号加载清空旧账号数据；登出清掉仅登录态可见的区块', () async {
      int? uid = 1;
      final _FakeRepo repo = _FakeRepo();
      final HomeStore store = HomeStore(
        repo,
        uidProvider: () => uid,
        nicknameProvider: () => uid == 1 ? '甲' : (uid == 2 ? '乙' : ''),
      );

      await store.load();
      expect(store.uid, 1);
      expect(store.nickname, '甲');
      expect(store.blocks.single.title, '网络区块');
      expect(store.entries.single.title, '网络入口');
      expect(store.ranks.single.name, '网络榜单');
      expect(store.myPlaylists.single.name, '网络歌单');
      expect(repo.mineUids, <int>[1]);

      // 换成账号 2：即使页面没先 reset，load 也必须先丢弃账号 1 的全部内容。
      uid = 2;
      repo.onBlocks = () async =>
          Ok<List<HomeBlock>>(<HomeBlock>[_block('二号区块')]);
      repo.onEntries = () async =>
          Ok<List<HomeEntry>>(<HomeEntry>[_entry('二号入口')]);
      repo.onToplists = () async => Ok<List<Rank>>(<Rank>[_rank(2, '二号榜单')]);
      repo.onMine = (int user) async =>
          Ok<List<Playlist>>(<Playlist>[_playlist(22, '二号歌单')]);
      repo.onNames = (int id) async => Ok<List<String>>(<String>['二号歌曲']);

      final Future<void> loading = store.load();
      expect(store.blocks, isEmpty, reason: '换号后不能继续露着上一位用户的首页');
      expect(store.entries, isEmpty);
      expect(store.ranks, isEmpty);
      expect(store.myPlaylists, isEmpty);
      expect(store.loading, isTrue);
      await loading;

      expect(store.uid, 2);
      expect(store.nickname, '乙');
      expect(store.blocks.single.title, '二号区块');
      expect(store.entries.single.title, '二号入口');
      expect(store.ranks.single.name, '二号榜单');
      expect(store.ranks.single.tracks, <String>['二号歌曲']);
      expect(store.myPlaylists.single.name, '二号歌单');
      expect(repo.mineUids, <int>[1, 2]);

      // 登出：公共区块还能显示，但入口、我的歌单与封面不能再留给上一位用户。
      uid = null;
      // 即使接口没按约定清空、仍回了登录态入口，游客也不该看到上一位用户的入口。
      await store.load();
      expect(store.uid, isNull);
      expect(store.loggedIn, isFalse);
      expect(store.nickname, '');
      expect(store.blocks, isNotEmpty, reason: '退出账号不应清掉游客也能看的推荐内容');
      expect(store.entries, isEmpty);
      expect(store.myPlaylists, isEmpty);
      expect(store.dailyCover, '');
      expect(repo.mineUids, <int>[1, 2], reason: '游客态不应请求「我的歌单」');
      store.dispose();
    });
    test('不匹配的 hydrate 会清盘；成功加载写的是当前 uid 的快照', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'neteasy_home_store_test_',
      );
      try {
        int uid = 2;
        final _FakeRepo repo = _FakeRepo();
        final HomeSnapshotStore snapshots = HomeSnapshotStore(
          directory: () async => dir,
        );
        final HomeStore store = HomeStore(
          repo,
          uidProvider: () => uid,
          nicknameProvider: () => '小乙',
          snapshotStore: snapshots,
        );

        final File file = File(
          '${dir.path}${Platform.pathSeparator}${HomeSnapshotStore.fileName}',
        );
        await snapshots.save(_snapshot(uid: 1));
        expect(file.existsSync(), isTrue);
        expect(await snapshots.load(), isNotNull);
        store.hydrate(_snapshot(uid: 1));
        expect(store.blocks, isEmpty);
        await _waitForFile(file, present: false, reason: '属于旧账号的快照不能继续留在磁盘上');

        await store.load();
        await _waitForFile(file, present: true, reason: '加载成功后应写入当前身份的快照');
        final HomeSnapshot? saved = await snapshots.load();
        expect(saved!.uid, 2);
        expect(saved.loggedIn, isTrue);
        expect(saved.nickname, '小乙');
        expect(saved.blocks.single.title, '网络区块');
        expect(saved.entries.single.title, '网络入口');

        store.reset();
        expect(store.blocks, isEmpty);
        expect(store.uid, isNull);
        expect(store.loading, isTrue);
        await _waitForFile(
          file,
          present: false,
          reason: '登录态变化时 reset 也要一并清掉落盘入口',
        );
        expect(uid, 2);
        store.dispose();
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('加载失败态与刷新提示', () {
    test('首次加载区块与榜单都失败：给出错误且不算刷新失败', () async {
      final _FakeRepo repo = _FakeRepo();
      repo.onBlocks = () async => const Err<List<HomeBlock>>(AppError('首页断网'));
      repo.onToplists = () async => const Err<List<Rank>>(AppError('榜单断网'));
      final HomeStore store = HomeStore(repo, uidProvider: () => null);

      await store.load();
      expect(store.loading, isFalse);
      expect(store.blocks, isEmpty);
      expect(store.ranks, isEmpty);
      expect(store.error, '首页断网', reason: '整页无内容时才显示错误页');
      expect(store.refreshError, isNull, reason: '没有旧内容可保留，不应再提示一次刷新失败');
      store.dispose();
    });
    test('已有内容时区块刷新失败：保留旧内容并记录刷新错误，成功后清掉', () async {
      final _FakeRepo repo = _FakeRepo();
      final HomeStore store = HomeStore(repo, uidProvider: () => 1);
      await store.load();
      final List<HomeBlock> oldBlocks = store.blocks;
      expect(store.error, isNull);
      expect(store.refreshError, isNull);

      repo.onBlocks = () async => const Err<List<HomeBlock>>(AppError('刷新断网'));
      await store.load();
      expect(store.blocks, same(oldBlocks), reason: '刷新失败不能清空已经画出来的内容');
      expect(store.blocks.single.title, '网络区块');
      expect(store.ranks.single.name, '网络榜单');
      expect(store.entries.single.title, '网络入口');
      expect(store.loading, isFalse);
      expect(store.error, isNull, reason: '有旧内容就保留列表，不该切回整页错误');
      expect(store.refreshError, '刷新断网', reason: '列表保留时也要告诉页面这次刷新失败');

      repo.onBlocks = () async =>
          Ok<List<HomeBlock>>(<HomeBlock>[_block('恢复后的区块')]);
      await store.load();
      expect(store.refreshError, isNull, reason: '下一次加载开始就要清掉上次的提示');
      expect(store.blocks.single.title, '恢复后的区块');
      store.dispose();
    });
    test('榜单刷新失败时保留旧榜单，提示优先报首页主体', () async {
      final _FakeRepo repo = _FakeRepo();
      final HomeStore store = HomeStore(repo, uidProvider: () => 1);
      await store.load();
      final List<Rank> oldRanks = store.ranks;

      repo.onBlocks = () async =>
          Ok<List<HomeBlock>>(<HomeBlock>[_block('新区块')]);
      repo.onToplists = () async => const Err<List<Rank>>(AppError('榜单刷新失败'));
      await store.load();
      expect(store.blocks.single.title, '新区块', reason: '区块成功仍正常替换');
      expect(store.ranks, same(oldRanks), reason: '榜单失败不能用空列表覆盖旧榜单');
      expect(store.error, isNull);
      expect(store.refreshError, '榜单刷新失败');

      // 多个区块同时失败时，优先提示首页主体的错误。
      repo.onBlocks = () async =>
          const Err<List<HomeBlock>>(AppError('首页主体失败'));
      await store.load();
      expect(store.refreshError, '首页主体失败');
      expect(store.blocks.single.title, '新区块');
      expect(store.ranks, same(oldRanks));
      store.dispose();
    });
  });

  group('身份待确认的只读预览', () {
    test('有凭证但身份未确认：可看旧快照，load 不请求不写盘，确认同账号后恢复正式态', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'neteasy_home_preview_',
      );
      final HomeSnapshotStore snapshots = HomeSnapshotStore(
        directory: () async => dir,
      );
      try {
        final _FakeRepo repo = _FakeRepo();
        int blockCalls = 0;
        repo.onBlocks = () async {
          blockCalls++;
          return Ok<List<HomeBlock>>(<HomeBlock>[_block('网络区块')]);
        };
        int? uid;
        final HomeStore store = HomeStore(
          repo,
          uidProvider: () => uid,
          snapshotStore: snapshots,
        );
        final HomeSnapshot cached = _snapshot(uid: 1);

        store.preview(cached);
        expect(store.identityUnverified, isTrue);
        expect(store.blocks.single.title, '旧区块');
        expect(store.entries.single.title, '旧入口');
        expect(store.uid, 1);
        expect(store.loading, isFalse);

        await store.load();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(blockCalls, 0, reason: '身份未确认不能发首页请求');
        expect(repo.mineUids, isEmpty, reason: '更不能按错误的 uid 拉我的歌单');
        expect(store.blocks.single.title, '旧区块');
        expect(store.identityUnverified, isTrue);
        expect(store.loading, isFalse);
        expect(
          File(
            '${dir.path}${Platform.pathSeparator}${HomeSnapshotStore.fileName}',
          ).existsSync(),
          isFalse,
          reason: '预览只读，不应写一份临时游客或旧账号快照',
        );

        uid = 1;
        store.hydrate(cached);
        expect(store.identityUnverified, isFalse);
        expect(store.blocks.single.title, '旧区块');
        await store.load();
        expect(blockCalls, 1);
        expect(store.blocks.single.title, '网络区块');
        store.dispose();
      } finally {
        // HomeStore 的落盘不阻塞页面，等它排队的写入收尾后再删临时目录。
        await snapshots.clear();
        await dir.delete(recursive: true);
      }
    });

    test('确认后发现已换号：立即清掉旧账号预览与磁盘快照', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'neteasy_home_preview_mismatch_',
      );
      final HomeSnapshotStore snapshots = HomeSnapshotStore(
        directory: () async => dir,
      );
      try {
        final _FakeRepo repo = _FakeRepo();
        int? uid;
        final HomeStore store = HomeStore(
          repo,
          uidProvider: () => uid,
          snapshotStore: snapshots,
        );
        final HomeSnapshot cached = _snapshot(uid: 1);
        await snapshots.save(cached);
        final File file = File(
          '${dir.path}${Platform.pathSeparator}${HomeSnapshotStore.fileName}',
        );
        expect(file.existsSync(), isTrue);

        store.preview(cached);
        expect(store.blocks.single.title, '旧区块');
        uid = 2;
        store.hydrate(cached);

        expect(store.identityUnverified, isFalse);
        expect(store.blocks, isEmpty, reason: '新账号不能继续看到旧账号的预览');
        expect(store.entries, isEmpty);
        expect(store.myPlaylists, isEmpty);
        expect(store.uid, isNull);
        expect(store.loading, isTrue);
        await _waitForFile(file, present: false, reason: '身份不匹配应清盘');
        store.dispose();
      } finally {
        await snapshots.clear();
        await dir.delete(recursive: true);
      }
    });

    test('游客或没有 uid 的快照不能当作待确认的登录预览', () async {
      final _FakeRepo repo = _FakeRepo();
      final HomeStore store = HomeStore(repo, uidProvider: () => null);
      final HomeSnapshot guest = HomeSnapshot(
        loggedIn: false,
        uid: null,
        nickname: '',
        dailyCover: '',
        entries: const <HomeEntry>[],
        blocks: <HomeBlock>[_block('游客缓存')],
        ranks: const <Rank>[],
        myPlaylists: const <Playlist>[],
      );

      store.preview(guest);
      expect(store.blocks, isEmpty);
      expect(store.identityUnverified, isFalse);
      expect(store.loading, isTrue);
      store.dispose();
    });
  });
}
