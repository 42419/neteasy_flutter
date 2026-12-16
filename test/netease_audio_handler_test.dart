import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:neteasy_flutter/player/netease_audio_handler.dart';
import 'package:neteasy_flutter/utils/result.dart';
import 'package:neteasy_flutter/viewmodels/song_url.dart';

/// 处理器只向 just_audio 要播放状态和一个播放入口；用假播放器测异步失败路径，
/// 不需要真的初始化 Android AudioService。
class _FakePlayer extends Fake implements AudioPlayer {
  final StreamController<PlaybackEvent> _events =
      StreamController<PlaybackEvent>.broadcast();
  final StreamController<ProcessingState> _states =
      StreamController<ProcessingState>.broadcast();

  final List<String> setUrlCalls = <String>[];
  final List<String> calls = <String>[];
  Future<void> Function(String url)? onSetUrl;
  Future<void> Function()? onStop;
  Future<void> Function()? onPause;
  Future<void> Function()? onSeek;
  Future<void> Function()? onPlay;

  @override
  bool playing = false;

  @override
  ProcessingState processingState = ProcessingState.idle;

  @override
  Duration position = Duration.zero;

  @override
  Duration bufferedPosition = Duration.zero;

  @override
  Duration? duration;

  @override
  double speed = 1;
  int playCalls = 0;

  @override
  Stream<PlaybackEvent> get playbackEventStream => _events.stream;

  @override
  Stream<ProcessingState> get processingStateStream => _states.stream;

  @override
  PlaybackEvent get playbackEvent => PlaybackEvent(
    processingState: processingState,
    updatePosition: position,
    bufferedPosition: bufferedPosition,
    duration: duration,
  );

  void _emit() {
    if (!_events.isClosed) {
      _events.add(playbackEvent);
    }
  }

  void emitState(ProcessingState state) {
    processingState = state;
    _states.add(state);
    _emit();
  }

  @override
  Future<Duration?> setUrl(
    String url, {
    Map<String, String>? headers,
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    setUrlCalls.add(url);
    calls.add('setUrl');
    final Future<void> Function(String url)? hook = onSetUrl;
    if (hook != null) {
      await hook(url);
    }
    processingState = ProcessingState.ready;
    _emit();
    return duration;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    playCalls++;
    final Future<void> Function()? hook = onPlay;
    if (hook != null) {
      await hook();
    }
    playing = true;
    _emit();
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    final Future<void> Function()? hook = onPause;
    if (hook != null) {
      await hook();
    }
    playing = false;
    _emit();
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    final Future<void> Function()? hook = onStop;
    if (hook != null) {
      await hook();
    }
    playing = false;
    processingState = ProcessingState.idle;
    _emit();
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    calls.add('seek');
    final Future<void> Function()? hook = onSeek;
    if (hook != null) {
      await hook();
    }
    this.position = position ?? Duration.zero;
    _emit();
  }

  Future<void> close() async {
    await _events.close();
    await _states.close();
  }
}

MediaItem _item(int id) => MediaItem(id: '$id', title: '歌$id');

void main() {
  // 原处理器通过 MethodChannel 申请 CPU/Wi-Fi 锁，先拿到测试 binding
  // （未注册的原生通道会按 MissingPluginException 被内部吞掉）。
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePlayer fake;
  late NeteaseAudioHandler handler;

  setUp(() {
    fake = _FakePlayer();
    handler = NeteaseAudioHandler(player: fake);
  });

  tearDown(() async {
    await fake.close();
  });

  test('确认后端、取地址或加载抛异常后都退出 loading，并可重新播放', () async {
    int done = 0;
    handler.ensureServerReady = () async {
      if (done == 0) {
        throw StateError('后端不可达');
      }
    };
    handler.urlResolver = (int songId) async {
      if (done == 1) {
        throw StateError('地址解析异常');
      }
      return Ok<SongUrl>(SongUrl(url: 'https://cdn.test/$songId.mp3'));
    };
    fake.onSetUrl = (String url) async {
      if (done == 2) {
        throw StateError('地址过期');
      }
    };

    for (done = 0; done < 3; done++) {
      // 故意不 await：这些路径在修复前会卡在 Future 里，等它就是等死锁
      final Future<void> loading = handler.playQueue(<MediaItem>[_item(1)], 0);
      await pumpEventQueue(times: 20);
      expect(fake.calls.where((String c) => c == 'play'), isEmpty);
      expect(
        handler.playbackState.value.processingState,
        isNot(AudioProcessingState.loading),
        reason: '第 ${done + 1} 种异常不应把 loading 卡住',
      );
      expect(handler.playbackState.value.playing, isFalse);
      await loading.timeout(const Duration(seconds: 1));
    }
    expect(fake.setUrlCalls, <String>['https://cdn.test/1.mp3']);

    // 单曲队列失败不会自动换歌；再次点播放应重新走一遍并成功
    await handler.play();
    expect(fake.playCalls, 1);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(fake.setUrlCalls.last, 'https://cdn.test/1.mp3');
  });

  test('失败提示出现后马上暂停，600ms 后不会自动跳到下一首', () async {
    final List<int> resolved = <int>[];
    handler.urlResolver = (int songId) async {
      resolved.add(songId);
      return Err<SongUrl>(const AppError('暂时无法播放'));
    };
    final Completer<void> firstFailed = Completer<void>();
    final StreamSubscription<String> messageSub = handler.messages.listen((
      String message,
    ) {
      if (!firstFailed.isCompleted) {
        firstFailed.complete();
      }
    });

    final Future<void> playing = handler.playQueue(<MediaItem>[
      _item(1),
      _item(2),
    ], 0);
    await firstFailed.future.timeout(const Duration(seconds: 1));
    // 此刻处理器正处在「失败后等 600ms 再自动切下一首」的延迟里
    await handler.pause();
    await playing.timeout(const Duration(seconds: 2));
    await Future<void>.delayed(const Duration(milliseconds: 700));

    expect(resolved, <int>[1]);
    expect(fake.setUrlCalls, isEmpty);
    expect(handler.mediaItem.value?.id, '1');
    expect(fake.playing, isFalse);
    await messageSub.cancel();
  });

  test('正常播完后暂停被播放器抛错，异常就地吸收', () async {
    handler.urlResolver = (int songId) async =>
        Ok<SongUrl>(SongUrl(url: 'https://cdn.test/$songId.mp3'));
    await handler.setRepeatMode(AudioServiceRepeatMode.none);
    await handler.playQueue(<MediaItem>[_item(7)], 0);
    expect(fake.playCalls, 1);

    final List<Object> zoneErrors = <Object>[];
    final Completer<void> pauseAttempted = Completer<void>();
    fake.onPause = () async {
      if (!pauseAttempted.isCompleted) {
        pauseAttempted.complete();
      }
      throw StateError('暂停通道异常');
    };
    await runZonedGuarded(
      () async {
        fake.emitState(ProcessingState.completed);
        await pauseAttempted.future.timeout(const Duration(seconds: 1));
        await pumpEventQueue(times: 10);
      },
      (Object error, StackTrace stack) {
        zoneErrors.add(error);
      },
    );

    expect(zoneErrors, isEmpty);
    expect(fake.calls.where((String c) => c == 'seek'), isEmpty);
  });

  test('单曲循环回到开头时暂停，seek 完成后不能自动恢复播放', () async {
    handler.urlResolver = (int songId) async =>
        Ok<SongUrl>(SongUrl(url: 'https://cdn.test/$songId.mp3'));
    await handler.setRepeatMode(AudioServiceRepeatMode.one);
    await handler.playQueue(<MediaItem>[_item(8)], 0);
    expect(fake.playCalls, 1);

    final Completer<void> seekStarted = Completer<void>();
    final Completer<void> seekGate = Completer<void>();
    fake.onSeek = () async {
      if (!seekStarted.isCompleted) {
        seekStarted.complete();
      }
      await seekGate.future;
    };
    fake.emitState(ProcessingState.completed);
    await seekStarted.future.timeout(const Duration(seconds: 1));

    await handler.pause();
    expect(fake.playing, isFalse);
    seekGate.complete();
    await pumpEventQueue(times: 20);

    expect(fake.playCalls, 1, reason: '用户已经暂停，旧的回开头流程不能再调用 play');
    expect(fake.playing, isFalse);
  });
}
