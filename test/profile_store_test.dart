import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/api/ncm_repository.dart';
import 'package:neteasy_flutter/stores/profile_store.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/playlist.dart';
import 'package:neteasy_flutter/viewmodels/song.dart';
import 'package:neteasy_flutter/viewmodels/user_profile.dart';

/// 七个接口各留一个可替换的实现；其余成员交给 `Fake` 兜底。
class _FakeRepo extends Fake implements NcmRepository {
  Future<Result<UserProfile>> Function() onDetail = () async =>
      const Ok<UserProfile>(UserProfile(uid: 42, nickname: '小满'));
  Future<Result<({int level, bool svipActive})>> Function() onVip = () async =>
      const Ok<({int level, bool svipActive})>((level: 5, svipActive: true));
  Future<Result<int>> Function() onBadge = () async => const Ok<int>(3);
  Future<Result<int>> Function() onHours = () async => const Ok<int>(120);
  Future<Result<({int created, int collected})>> Function() onSub = () async =>
      const Ok<({int created, int collected})>((created: 2, collected: 7));
  Future<Result<List<Playlist>>> Function() onPlaylists = () async =>
      Ok<List<Playlist>>(<Playlist>[
        const Playlist(id: 1, name: '我喜欢的音乐', coverUrl: '', creatorId: 42),
      ]);
  Future<Result<Song?>> Function() onTopSong = () async =>
      const Ok<Song?>(Song(id: 9, name: '常听', artist: '歌手'));

  @override
  Future<Result<UserProfile>> userDetailNew(int uid) => onDetail();

  @override
  Future<Result<({int level, bool svipActive})>> vipStatus() => onVip();

  @override
  Future<Result<int>> badgeCount(int uid) => onBadge();

  @override
  Future<Result<int>> listenHours() => onHours();

  @override
  Future<Result<({int created, int collected})>> subcount() => onSub();

  @override
  Future<Result<List<Playlist>>> userPlaylists(int uid, {int limit = 30}) =>
      onPlaylists();

  @override
  Future<Result<Song?>> weeklyTopSong(int uid) => onTopSong();
}

void main() {
  late _FakeRepo repo;
  late ProfileStore store;

  setUp(() {
    repo = _FakeRepo();
    store = ProfileStore(repo, uidProvider: () => 42);
  });

  tearDown(() => store.dispose());

  test('七个接口都成功：汇总成一个 ProfileSummary', () async {
    await store.load();

    expect(store.error, isNull);
    expect(store.data, isNotNull);
    expect(store.data!.user.nickname, '小满');
    expect(store.data!.vipLevel, 5);
    expect(store.data!.svipActive, isTrue);
    expect(store.data!.badgeCount, 3);
    expect(store.data!.listenHours, 120);
    expect(store.data!.createdPlaylists, 2);
    expect(store.data!.collectedPlaylists, 7);
    expect(store.data!.playlists, hasLength(1));
    expect(store.data!.topSongCover, isNotNull);
  });

  test('统计接口失败时沿用上一次的值，不被 0 / 空冲掉', () async {
    await store.load();
    final int? firstHours = store.data!.listenHours;

    // 第二轮：详情成功，但 VIP / 时长 / 徽章都挂了
    repo.onVip = () async =>
        Err<({int level, bool svipActive})>(AppError('vip 挂了'));
    repo.onHours = () async => Err<int>(AppError('时长挂了'));
    repo.onBadge = () async => Err<int>(AppError('徽章挂了'));
    await store.load();

    expect(store.data!.vipLevel, 5, reason: '保留旧值');
    expect(store.data!.listenHours, firstHours);
    expect(store.data!.badgeCount, 3);
    expect(store.error, isNull, reason: '整页不该变错误页');
  });

  test('详情失败且没有旧数据：整页错误，不留半份数据', () async {
    repo.onDetail = () async => Err<UserProfile>(AppError('详情挂了'));

    await store.load();

    expect(store.data, isNull);
    expect(store.error, '详情挂了');
    expect(store.loading, isFalse);
  });

  test('详情失败但有旧数据：保留旧内容，不报错', () async {
    await store.load();
    repo.onDetail = () async => Err<UserProfile>(AppError('详情挂了'));

    await store.load();

    expect(store.data, isNotNull);
    expect(store.error, isNull);
  });

  test('未登录时清空（页面显示登录入口）', () async {
    await store.load();
    expect(store.data, isNotNull);

    final ProfileStore loggedOut = ProfileStore(repo, uidProvider: () => null);
    await loggedOut.load();

    expect(loggedOut.data, isNull);
    expect(loggedOut.error, isNull);
    loggedOut.dispose();
  });
}
