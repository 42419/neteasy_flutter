import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../player/playback_feed.dart';
import '../viewmodels/song.dart';

/// 播放状态：界面层只和它打交道，不直接碰音频服务。
///
/// 真正在后台跑的是 `NeteaseAudioHandler`（通知栏、锁屏也控制它），
/// 这里把它的流收成界面要的几个字段。只有界面关心的字段变了才通知，
/// 缓冲进度这类高频更新不会引起整页重建。
class PlayerStore extends ChangeNotifier {
  PlayerStore(this._handler) {
    _subscriptions.addAll(<StreamSubscription<Object?>>[
      _handler.mediaItem.listen((MediaItem? item) {
        _current = item;
        _safeNotify();
      }),
      _handler.playbackState.listen(_onPlaybackState),
    ]);
  }

  final PlaybackFeed _handler;
  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];

  MediaItem? _current;
  bool _playing = false;
  AudioProcessingState _processing = AudioProcessingState.idle;
  PlaybackState? _playbackState;

  /// 已经 dispose 过：流是音频服务推过来的，取消订阅又是异步的，
  /// 取消完成前可能还有一帧事件到达，这之后再 notify 就是
  /// "used after being disposed"。
  bool _disposed = false;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// 当前这首（含放到一半被暂停的）；还没放过任何歌时为 null
  MediaItem? get current => _current;

  bool get hasMedia => _current != null;

  /// 用户视角的「在播放」：正在取地址 / 缓冲时也算，界面显示暂停键
  bool get playing => _playing;

  /// 正在取地址或缓冲，界面用转圈代替播放键
  bool get loading =>
      _processing == AudioProcessingState.loading ||
      _processing == AudioProcessingState.buffering;

  /// 当前歌曲 id，列表据此高亮正在播放的那一行
  int? get currentSongId => int.tryParse(_current?.id ?? '');

  /// 当前播放位置（按最近一次 PlaybackState 的 updateTime 外推）。
  ///
  /// 不订阅 `AudioService.position`：audio_service 0.18.19 的静态位置流
  /// 每次被 listen 都会创建一个 `Timer.periodic`，而 onCancel 不取消它，
  /// 暂停、退订甚至组件销毁后仍在后台唤醒。进度环自己按帧读这个快照。
  Duration get position => _playbackState?.position ?? Duration.zero;

  /// 要提示用户的话（无法播放、只能试听）
  Stream<String> get messages => _handler.messages;

  /// 当前队列（歌曲信息，不含播放地址）。播放页与队列页用它排版
  Stream<List<MediaItem>> get queue => _handler.queue;

  void _onPlaybackState(PlaybackState state) {
    final PlaybackState? previous = _playbackState;
    final bool changed =
        state.playing != _playing || state.processingState != _processing;
    // 暂停时没有 Ticker，seek 只改 updatePosition；也要通知进度环一次。
    // 播放中的 updateTime 每次事件都会变，不能据此 notify，否则高频重建。
    final bool pausedSeek =
        !changed &&
        !state.playing &&
        previous != null &&
        state.updatePosition != previous.updatePosition;
    _playing = state.playing;
    _processing = state.processingState;
    _playbackState = state;
    if (changed || pausedSeek) {
      _safeNotify();
    }
  }

  /// 把 [songs] 作为播放队列，从 [index] 开始放。
  ///
  /// [sourceId] 是这个队列的来源（歌单 id、专辑 id），听歌上报时带上；
  /// 没有明确来源（每日推荐、搜索结果）就不传。
  Future<void> playQueue(
    List<Song> songs, {
    int index = 0,
    int? sourceId,
  }) async {
    if (songs.isEmpty) {
      return;
    }
    await _handler.playQueue(
      songs.map((Song song) => _toMediaItem(song, sourceId)).toList(),
      index,
    );
  }

  Future<void> toggle() => _playing ? _handler.pause() : _handler.play();

  Future<void> next() => _handler.skipToNext();

  Future<void> previous() => _handler.skipToPrevious();

  Future<void> seek(Duration position) => _handler.seek(position);

  MediaItem _toMediaItem(Song song, int? sourceId) {
    return MediaItem(
      id: '${song.id}',
      title: song.name,
      artist: song.artist,
      album: song.albumName,
      duration: song.durationMs > 0
          ? Duration(milliseconds: song.durationMs)
          : null,
      artUri: _artUri(song.coverUrl),
      extras: sourceId == null ? null : <String, Object?>{'sourceId': sourceId},
    );
  }

  /// 通知栏、锁屏封面：https + CDN 300px 缩略图（原图动辄几百 KB）
  Uri? _artUri(String raw) {
    final String url = raw.trim();
    if (url.isEmpty) {
      return null;
    }
    final String secure = url.startsWith('http://')
        ? 'https://${url.substring(7)}'
        : url;
    return Uri.tryParse(
      secure.contains('?') ? secure : '$secure?param=300y300',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    for (final StreamSubscription<Object?> sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }
}
