/// 播放失败后的降级规则（纯函数，方便单测）。
///
/// 放在这里而不是 `NeteaseAudioHandler` 里：失败次数、队列长度、下一首下标
/// 都是纯数据，判断逻辑抽出来才能测「连败 3 首就停」这种边界。
library;

/// 连着放不了几首就停：不要让一个坏队列把后面的歌全刷一遍。
const int maxConsecutiveFailures = 3;

/// 这首放不了之后要不要自动跳下一首。
///
/// 三种情况不跳：
/// - 已经连续失败到上限（[maxConsecutiveFailures]）——再跳也是白跳
/// - 队列里只有一首——没得跳
/// - 没有下一首（单曲循环 / 已到队尾且不循环）
bool shouldSkipAfterFailure({
  required int failures,
  required int queueLength,
  required int? nextIndex,
}) {
  return failures < maxConsecutiveFailures &&
      queueLength > 1 &&
      nextIndex != null;
}
