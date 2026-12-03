/// 一次听歌记录：听了哪首、从哪来的、实际听了多少秒。
class ListenRecord {
  const ListenRecord({
    required this.songId,
    required this.sourceId,
    required this.seconds,
  });

  final int songId;

  /// 来源（歌单 id、专辑 id）；没有来源为 null
  final int? sourceId;

  /// 实际出声的秒数，不是歌曲总时长
  final int seconds;
}

/// 给当前这首歌计「实际听了多久」，用来做听歌上报（`/scrobble`）。
///
/// 只数**真正在出声**的时间：暂停、缓冲、加载都不算；拖进度条也不会多算，
/// 因为数的是时钟走过的时间，不是进度条位置。每首歌一次，切走或播完时 [finish]。
class ListenTracker {
  ListenTracker({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// 听满这么多秒才算听过一次。被很快切走的（试听了几秒）不上报，
  /// 免得「最近播放」和听歌计数被误触刷满。
  static const int minSeconds = 30;

  final DateTime Function() _clock;

  int? _songId;
  int? _sourceId;
  int _threshold = minSeconds;
  Duration _accumulated = Duration.zero;

  /// 正在计时的起点；null 表示这会儿没在出声
  DateTime? _since;

  /// 有没有在记某一首歌
  bool get active => _songId != null;

  /// 开始记一首新歌。上一首要先 [finish] 或 [cancel]，这里会直接覆盖。
  ///
  /// [duration] 是歌曲总时长：比 30 秒还短的短曲，听到 80% 就算一次。
  void begin(int songId, {int? sourceId, Duration? duration}) {
    _songId = songId;
    _sourceId = sourceId;
    _accumulated = Duration.zero;
    _since = null;
    final int total = duration?.inSeconds ?? 0;
    _threshold = (total > 0 && total * 0.8 < minSeconds)
        ? (total * 0.8).ceil()
        : minSeconds;
  }

  /// 通知「现在是不是在出声」。重复通知同一个状态没有副作用。
  void setPlaying(bool playing) {
    if (_songId == null) {
      return;
    }
    final DateTime now = _clock();
    if (playing) {
      _since ??= now;
    } else {
      final DateTime? since = _since;
      if (since != null) {
        _accumulated += now.difference(since);
        _since = null;
      }
    }
  }

  /// 结算：听够了返回记录，不够返回 null；之后回到「没在记」的状态。
  ListenRecord? finish() {
    final int? songId = _songId;
    if (songId == null) {
      return null;
    }
    setPlaying(false);
    final int seconds = _accumulated.inSeconds;
    final ListenRecord? record = seconds >= _threshold
        ? ListenRecord(songId: songId, sourceId: _sourceId, seconds: seconds)
        : null;
    cancel();
    return record;
  }

  /// 丢掉当前这首的计时，不上报（比如这首根本没放出来）。
  void cancel() {
    _songId = null;
    _sourceId = null;
    _accumulated = Duration.zero;
    _since = null;
    _threshold = minSeconds;
  }
}
