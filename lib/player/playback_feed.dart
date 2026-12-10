import 'package:audio_service/audio_service.dart';

/// [PlayerStore] 需要的那部分播放器能力。
///
/// 存在的意义只有一个：让界面层依赖「能播什么」，而不是具体的
/// [NeteaseAudioHandler]。好处是 store 的单测可以用普通 `StreamController`
/// 顶掉播放器，不需要把 `audio_service` / `just_audio` 也拉起来。
///
/// 方法签名的类型刻意用 `audio_service` 的 `MediaItem` / `PlaybackState`：
/// store 本来就是给通知栏/锁屏做适配的那一层，换一套模型反而要多转一次。
abstract interface class PlaybackFeed {
  /// 当前这首（含暂停中的）
  Stream<MediaItem?> get mediaItem;

  /// 播放状态；缓冲进度这类高频更新不在里面
  Stream<PlaybackState> get playbackState;

  /// 要给用户看的提示（放不了、只能试听）
  Stream<String> get messages;

  /// 当前队列。播放页 / 队列页要按它排版，取的是歌曲信息而不是地址
  Stream<List<MediaItem>> get queue;

  Future<void> playQueue(List<MediaItem> items, int index);

  Future<void> play();

  Future<void> pause();

  Future<void> skipToNext();

  Future<void> skipToPrevious();

  Future<void> seek(Duration position);
}
