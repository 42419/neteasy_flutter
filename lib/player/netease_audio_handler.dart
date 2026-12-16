import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../utils/result.dart';
import '../viewmodels/song_url.dart';
import 'listen_tracker.dart';
import 'play_order.dart';
import 'playback_feed.dart';
import 'playback_locks.dart';
import 'playback_policy.dart';

/// 按歌曲 id 取播放地址（由仓库提供，见 `NcmRepository.songUrl`）。
typedef SongUrlResolver = Future<Result<SongUrl>> Function(int songId);

/// 上报一次听歌（由仓库的 `scrobble` 提供）：哪首歌、来源 id、实际听了多少秒。
typedef ScrobbleCallback = Future<void> Function(
  int songId,
  int? sourceId,
  int seconds,
);

/// 后台音频服务：通知栏、锁屏、耳机按键都走它。
///
/// 和普通「歌单播放器」的区别：网易云的播放地址会过期，所以队列里只放
/// 歌曲信息（[MediaItem]），**切到哪首才去取哪首的地址**，不把一串地址
/// 一次性塞给播放器。因此这里自己管队列下标，不用 just_audio 的播放列表。
class NeteaseAudioHandler extends BaseAudioHandler
    with SeekHandler
    implements PlaybackFeed {
  /// [player] 只用于测试注入假播放器；生产环境走 just_audio 的默认实例。
  NeteaseAudioHandler({AudioPlayer? player})
    : _player = player ?? AudioPlayer() {
    _init();
  }

  final AudioPlayer _player;

  /// 取播放地址的函数，仓库建好之后由外面注入
  SongUrlResolver? urlResolver;

  /// 取地址前先确认本地后端还在（不通就重启）。由外面注入，见 `app_router`。
  Future<void> Function()? ensureServerReady;

  /// 当前是否持着播放锁，避免每个播放事件都过一遍 MethodChannel
  bool _locksHeld = false;

  final StreamController<String> _messages =
      StreamController<String>.broadcast();

  /// 要告诉用户的话（无法播放、只能试听），界面层弹提示
  @override
  Stream<String> get messages => _messages.stream;

  /// 当前在队列里的位置，-1 表示还没开始放
  int _index = -1;

  /// 每次切歌 +1。取地址、加载都是异步的，回来时发现 token 变了
  /// 就说明用户已经切走了，结果直接丢掉，避免放出已经切走的歌。
  int _loadToken = 0;

  /// 正在取地址 / 加载：对外报告 loading，别露出播放器内部的 idle
  bool _resolving = false;

  /// 连续放不了的歌数；连着 3 首都失败就停下，不要一直往后翻
  int _failures = 0;

  RepeatKind _repeat = RepeatKind.all;
  bool _shuffle = false;

  /// 听歌上报：给当前这首计实际出声的时长，切走或播完时结算
  final ListenTracker _listen = ListenTracker();

  /// 上报听歌的函数，仓库建好后由外面注入；失败只打日志，不影响播放
  ScrobbleCallback? scrobbler;

  /// 现在能不能上报。没登录就不报，别白发一个注定无效的请求
  bool Function()? canScrobble;

  void _init() {
    _player.playbackEventStream.listen(
      _broadcast,
      onError: (Object error, StackTrace stackTrace) {
        // 播放中途出错（连接断了、地址失效）：当作这首放不了
        debugPrint('播放器错误: $error');
        final int token = _loadToken;
        final MediaItem? item = mediaItem.value;
        if (item != null) {
          unawaited(_onUnplayable(token, item, null));
        }
      },
    );
    _player.processingStateStream.listen((ProcessingState state) {
      if (state == ProcessingState.completed) {
        unawaited(_onCompleted());
      }
    });
  }

  // ---------- 对外入口 ----------

  /// 换一个播放队列，从 [index] 开始放。
  @override
  Future<void> playQueue(List<MediaItem> items, int index) async {
    if (items.isEmpty) {
      return;
    }
    queue.add(items);
    final int start = index < 0
        ? 0
        : (index >= items.length ? items.length - 1 : index);
    await _playAt(start);
  }

  @override
  Future<void> play() async {
    if (_resolving) {
      return;
    }
    // idle：被停掉过（出错、通知栏划掉），重新从当前这首加载
    if (_player.processingState == ProcessingState.idle) {
      if (_index >= 0) {
        await _playAt(_index);
      }
      return;
    }
    unawaited(_playQuietly());
  }

  @override
  Future<void> pause() async {
    // 取地址中的暂停要取消这次加载；失败后等待自动跳下一首的 600ms 也要作废。
    // 统一递增 token，旧流程回来发现代次变了就不会继续加载或切歌。
    _loadToken++;
    if (_resolving) {
      _resolving = false;
      await _player.stop();
      _broadcast(_player.playbackEvent);
      return;
    }
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    final int? next = nextIndex(
      current: _index,
      length: queue.value.length,
      repeat: _repeat,
      shuffle: _shuffle,
      manual: true,
    );
    if (next != null) {
      await _playAt(next);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    // 放了一会儿再点「上一首」，行为和主流播放器一样：先回到这首的开头
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    await _playAt(previousIndex(current: _index, length: queue.value.length));
  }

  @override
  Future<void> skipToQueueItem(int index) => _playAt(index);

  @override
  Future<void> stop() async {
    _finishListen();
    _loadToken++;
    _resolving = false;
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _repeat = switch (repeatMode) {
      AudioServiceRepeatMode.none => RepeatKind.none,
      AudioServiceRepeatMode.one => RepeatKind.one,
      AudioServiceRepeatMode.all => RepeatKind.all,
      AudioServiceRepeatMode.group => RepeatKind.all,
    };
    playbackState.add(playbackState.value.copyWith(repeatMode: repeatMode));
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    _shuffle = shuffleMode == AudioServiceShuffleMode.all;
    playbackState.add(playbackState.value.copyWith(shuffleMode: shuffleMode));
  }

  // ---------- 内部：切歌 ----------

  Future<void> _playAt(int index) async {
    final List<MediaItem> items = queue.value;
    if (index < 0 || index >= items.length) {
      return;
    }
    final int token = ++_loadToken;
    _index = index;
    final MediaItem item = items[index];
    mediaItem.add(item);
    // 上一首还在计时就先结算上报，再开始记这一首
    _finishListen();
    _beginListen(item);
    _resolving = true;
    _broadcast(_player.playbackEvent);

    try {
      try {
        await _player.stop();
      } on Object catch (error) {
        debugPrint('停止上一首失败: $error');
      }
      if (token != _loadToken) {
        return;
      }

      final int? songId = int.tryParse(item.id);
      final SongUrlResolver? resolver = urlResolver;
      if (songId == null || resolver == null) {
        await _onUnplayable(token, item, null);
        return;
      }
      // 切歌前先确认本地后端可达：息屏或进程被回收后可能「缓存了端口但没人监听」，
      // 不通就重启（JNI 幂等，后端还活着只是一次本地握手）
      await ensureServerReady?.call();
      if (token != _loadToken) {
        return;
      }
      final Result<SongUrl> result = await resolver(songId);
      if (token != _loadToken) {
        return;
      }
      if (result is! Ok<SongUrl>) {
        await _onUnplayable(
          token,
          item,
          result is Err<SongUrl> ? result.error.message : null,
        );
        return;
      }

      final SongUrl playable = result.value;
      await _player.setUrl(playable.url);
      if (token != _loadToken) {
        return;
      }
      _resolving = false;
      _failures = 0;
      if (playable.isTrial) {
        _messages.add('《${item.title}》只能试听片段');
      }
      _broadcast(_player.playbackEvent);
      unawaited(_playQuietly());
    } on PlayerInterruptedException {
      // 加载被下一次 setUrl 打断，说明用户已经切歌了，不是错误
      return;
    } on Object catch (error) {
      debugPrint('加载失败: $error');
      if (token == _loadToken) {
        await _onUnplayable(token, item, null);
      }
    } finally {
      // 确认后端、取地址或 setUrl 抛异常时也要退出 loading；若 token 已变，
      // 说明新的切歌或暂停已经接管状态，不能把它的状态清掉
      if (token == _loadToken && _resolving) {
        _resolving = false;
        _broadcast(_player.playbackEvent);
      }
    }
  }

  /// 发起播放，吞掉播放器异常。
  ///
  /// `just_audio` 的 `play()` 可能以 `PlayerException` 完成（例如地址过期），
  /// 直接 `unawaited` 会让异常进 Zone 无人处理；这里按「这首放不了」记一行日志，
  /// 真正的降级由 `playbackEventStream` 的 `onError` 负责。
  Future<void> _playQuietly() async {
    try {
      await _player.play();
    } on Object catch (error) {
      debugPrint('播放失败: $error');
    }
  }

  /// 这首放不了：提示一下，自动跳到下一首；连着失败太多次就停下。
  Future<void> _onUnplayable(int token, MediaItem item, String? reason) async {
    if (token != _loadToken) {
      return;
    }
    _listen.cancel();
    _resolving = false;
    _failures++;
    _messages.add('《${item.title}》${reason ?? '暂时无法播放'}');

    try {
      final int? next = nextIndex(
        current: _index,
        length: queue.value.length,
        repeat: _repeat,
        shuffle: _shuffle,
        manual: true,
      );
      final bool canSkip = shouldSkipAfterFailure(
        failures: _failures,
        queueLength: queue.value.length,
        nextIndex: next,
      );
      if (!canSkip || next == null) {
        _failures = 0;
        await _player.stop();
        _broadcast(_player.playbackEvent);
        return;
      }
      // 稍等一下再跳，免得提示一闪而过；期间用户切歌或暂停都会让 token 失效
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (token == _loadToken) {
        await _playAt(next);
      }
    } on Object catch (error) {
      // 这里由流监听 unawaited 调用，异常不能漏到 Zone 变成未处理错误
      debugPrint('播放失败后的收尾出错: $error');
    }
  }

  Future<void> _onCompleted() async {
    // 由 processingStateStream 的监听 unawaited 调用，所有异常就地消化
    final int token = _loadToken;
    try {
      // 这首播完了：先结算上报。单曲循环重放时，下面会重新开始记
      _finishListen();
      final int? next = nextIndex(
        current: _index,
        length: queue.value.length,
        repeat: _repeat,
        shuffle: _shuffle,
        manual: false,
      );
      if (next == null) {
        // 队尾且不循环：停在开头
        await _player.pause();
        await _player.seek(Duration.zero);
      } else if (next == _index) {
        final MediaItem? current = mediaItem.value;
        await _player.seek(Duration.zero);
        // 回开头也要等 seek 落定；期间点暂停或切歌，token 会变，不能重新开始播放。
        if (token != _loadToken) {
          return;
        }
        if (current != null) {
          _beginListen(current);
        }
        unawaited(_playQuietly());
      } else {
        await _playAt(next);
      }
    } on Object catch (error) {
      debugPrint('播放完成后的收尾出错: $error');
    }
  }

  // ---------- 内部：听歌上报 ----------

  /// 开始给 [item] 计时。来源 id 放在 `MediaItem.extras['sourceId']` 里。
  void _beginListen(MediaItem item) {
    final int? songId = int.tryParse(item.id);
    if (songId == null) {
      return;
    }
    final Object? source = item.extras?['sourceId'];
    _listen.begin(
      songId,
      sourceId: source is int ? source : null,
      duration: item.duration,
    );
  }

  /// 结算当前这首的听歌时长并上报；听得不够久的不报。
  void _finishListen() {
    final ListenRecord? record = _listen.finish();
    final ScrobbleCallback? report = scrobbler;
    if (record == null || report == null) {
      return;
    }
    if (!(canScrobble?.call() ?? true)) {
      return;
    }
    unawaited(_report(report, record));
  }

  Future<void> _report(ScrobbleCallback report, ListenRecord record) async {
    try {
      await report(record.songId, record.sourceId, record.seconds);
    } on Object catch (error) {
      debugPrint('听歌上报失败: $error');
    }
  }

  // ---------- 内部：把播放器状态同步给系统 ----------

  /// 只在状态翻转时过 MethodChannel；拿不到锁不影响播放。
  void _syncPlaybackLocks(bool want) {
    if (want == _locksHeld) {
      return;
    }
    _locksHeld = want;
    unawaited(want ? PlaybackLocks.acquire() : PlaybackLocks.release());
  }

  void _broadcast(PlaybackEvent event) {
    // 播放期间（含正在取地址）持 CPU / Wi-Fi 锁，暂停或停止立即释放
    _syncPlaybackLocks(_resolving || _player.playing);
    // 只有「播放器真的在出声」才计听歌时长：取地址、缓冲、暂停都不算
    _listen.setPlaying(
      !_resolving &&
          _player.playing &&
          _player.processingState == ProcessingState.ready,
    );
    final bool playing = _resolving ? true : _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const <MediaAction>{MediaAction.seek},
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: _resolving
            ? AudioProcessingState.loading
            : const <ProcessingState, AudioProcessingState>{
                ProcessingState.idle: AudioProcessingState.idle,
                ProcessingState.loading: AudioProcessingState.loading,
                ProcessingState.buffering: AudioProcessingState.buffering,
                ProcessingState.ready: AudioProcessingState.ready,
                ProcessingState.completed: AudioProcessingState.completed,
              }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _index >= 0 ? _index : null,
      ),
    );
  }
}
