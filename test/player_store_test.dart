import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neteasy_flutter/player/playback_feed.dart';
import 'package:neteasy_flutter/stores/player_store.dart';

/// 用普通 `StreamController` 顶掉真实播放器：`PlayerStore` 只依赖
/// [PlaybackFeed]，测试不用把 `audio_service` / `just_audio` 拉起来。
class _FakeFeed implements PlaybackFeed {
  final StreamController<MediaItem?> _items =
      StreamController<MediaItem?>.broadcast();
  final StreamController<PlaybackState> _states =
      StreamController<PlaybackState>.broadcast();

  @override
  Stream<MediaItem?> get mediaItem => _items.stream;

  @override
  Stream<PlaybackState> get playbackState => _states.stream;

  @override
  Stream<String> get messages => const Stream<String>.empty();

  @override
  Stream<List<MediaItem>> get queue => const Stream<List<MediaItem>>.empty();

  void emitItem(MediaItem item) => _items.add(item);

  void emitState({
    required bool playing,
    required AudioProcessingState state,
    Duration updatePosition = Duration.zero,
    DateTime? updateTime,
  }) {
    _states.add(
      PlaybackState(
        playing: playing,
        processingState: state,
        updatePosition: updatePosition,
        updateTime: updateTime,
        controls: const <MediaControl>[],
      ),
    );
  }

  @override
  Future<void> playQueue(List<MediaItem> items, int index) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> skipToNext() async {}

  @override
  Future<void> skipToPrevious() async {}

  @override
  Future<void> seek(Duration position) async {}

  Future<void> close() async {
    await _items.close();
    await _states.close();
  }
}

void main() {
  late _FakeFeed feed;
  late PlayerStore store;

  setUp(() {
    feed = _FakeFeed();
    store = PlayerStore(feed);
  });

  tearDown(() async {
    await feed.close();
  });

  test('媒体变化写进 store 并通知一次', () async {
    int notifications = 0;
    store.addListener(() => notifications++);

    feed.emitItem(const MediaItem(id: '42', title: '歌名'));
    await pumpEventQueue();

    expect(store.currentSongId, 42);
    expect(store.hasMedia, isTrue);
    expect(notifications, 1);

    store.dispose();
  });

  test('播放状态没变就不通知（避免整页重建）', () async {
    int notifications = 0;
    store.addListener(() => notifications++);

    feed.emitState(playing: true, state: AudioProcessingState.ready);
    await pumpEventQueue();
    expect(store.playing, isTrue);
    expect(notifications, 1);

    feed.emitState(playing: true, state: AudioProcessingState.ready);
    await pumpEventQueue();
    expect(notifications, 1);

    store.dispose();
  });

  test('dispose 之后迟到的事件不再通知，也不抛 used-after-disposed', () async {
    int notifications = 0;
    store.addListener(() => notifications++);
    store.dispose();

    // 取消订阅是异步的，事件仍可能到达——正是之前会崩的那条路径
    feed.emitItem(const MediaItem(id: '7', title: '迟到'));
    feed.emitState(playing: true, state: AudioProcessingState.ready);
    await pumpEventQueue();

    expect(notifications, 0);
  });

  test('position 由最近一次 PlaybackState 外推；暂停后冻在 updatePosition', () async {
    feed.emitState(
      playing: true,
      state: AudioProcessingState.ready,
      updatePosition: const Duration(seconds: 10),
      updateTime: DateTime.now().subtract(const Duration(seconds: 2)),
    );
    await pumpEventQueue();

    final int playingMs = store.position.inMilliseconds;
    // 上界放宽到 14s，只验证“按 elapsed 外推到约 12s”，避免慢机器抖动误报。
    expect(playingMs, inInclusiveRange(11800, 14000));

    feed.emitState(
      playing: false,
      state: AudioProcessingState.ready,
      updatePosition: const Duration(seconds: 7),
    );
    await pumpEventQueue();
    expect(store.position, const Duration(seconds: 7));

    store.dispose();
  });

  test('暂停时 seek 改 updatePosition 只通知一次，不靠常驻 Timer 刷新', () async {
    feed.emitState(
      playing: false,
      state: AudioProcessingState.ready,
      updatePosition: const Duration(seconds: 3),
    );
    await pumpEventQueue();
    int notifications = 0;
    store.addListener(() => notifications++);

    feed.emitState(
      playing: false,
      state: AudioProcessingState.ready,
      updatePosition: const Duration(seconds: 8),
    );
    await pumpEventQueue();

    expect(notifications, 1);
    expect(store.position, const Duration(seconds: 8));
    store.dispose();
  });
}
