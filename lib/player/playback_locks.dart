import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 播放期间的 CPU / Wi-Fi 锁（原生实现见 `android/.../PlaybackLocks.kt`）。
///
/// 息屏后 CPU 会休眠、部分 ROM 还会把 Wi-Fi 数据通路降级或挂起，此时切歌要新建的连接
/// （本地后端取播放地址、CDN 取封面与音频流）会全部失败，表现是「像断网但没断网」。
/// 所以只在真正播放（含取地址中）时持有，暂停或停止立即释放。
///
/// 拿不到锁不影响播放：原生侧失败只记日志，这里也只记一行调试输出。
class PlaybackLocks {
  PlaybackLocks._();

  /// 与 `MainActivity.kt` 的 `PLAYBACK_CHANNEL` 必须一致。
  static const MethodChannel _channel = MethodChannel(
    'top.yunov.neteasy_flutter/playback_locks',
  );

  static Future<void> acquire() => _invoke('acquire');

  static Future<void> release() => _invoke('release');

  static Future<void> _invoke(String method) async {
    // 桌面 / 测试环境没有原生实现
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>(method);
    } on MissingPluginException {
      // 引擎不是由 Activity 拉起的（例如耳机键唤醒），channel 没注册：跳过
    } on PlatformException catch (error) {
      debugPrint('播放锁 $method 失败：${error.message}');
    }
  }
}
