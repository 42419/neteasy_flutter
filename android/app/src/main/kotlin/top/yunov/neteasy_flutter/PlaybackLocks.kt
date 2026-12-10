package top.yunov.neteasy_flutter

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.util.Log

/**
 * 播放期间的 CPU / Wi-Fi 锁。
 *
 * 息屏后系统会让 CPU 休眠，部分 ROM 还会把 Wi-Fi 数据通路降级或挂起；此时切歌要新建连接
 * （本地后端取播放地址、CDN 取封面与音频流）就会全部失败，表现是「像断网但没断网」。
 * 所以播放期间持有、暂停或停止立即释放，**不设固定超时**（否则 CPU 睡不下去耗电）。
 *
 * 生命周期跟着 audio_service 的前台服务走：进程被回收时锁随进程失效，
 * 不需要额外的清理路径。
 *
 * Wi-Fi 锁需要清单里的 `ACCESS_WIFI_STATE` / `CHANGE_WIFI_STATE`；没声明时
 * `createWifiLock` 会抛 `SecurityException`，这里只记一次日志然后彻底放弃，
 * 不影响播放与 CPU 锁。
 */
object PlaybackLocks {
    private const val TAG = "PlaybackLocks"
    private const val TAG_PREFIX = "neteasy::audio_playback"

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    /** 拿不到 Wi-Fi 锁（缺权限或被 ROM 拒）就别每次播放都再试一遍 */
    private var wifiLockUnavailable = false

    @Synchronized
    fun acquire(context: Context) {
        val app = context.applicationContext
        if (wakeLock?.isHeld != true) {
            val power = app.getSystemService(Context.POWER_SERVICE) as? PowerManager
            runCatching {
                wakeLock =
                    power
                        ?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, TAG_PREFIX)
                        ?.apply { setReferenceCounted(false); acquire() }
            }.onFailure { Log.w(TAG, "WakeLock 获取失败", it) }
        }
        if (!wifiLockUnavailable && wifiLock?.isHeld != true) {
            val wifi = app.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            runCatching {
                // Q 起官方推荐低延迟模式（专为音频这类延迟敏感的场景），旧系统只能用 HIGH_PERF
                val mode =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                    } else {
                        @Suppress("DEPRECATION")
                        WifiManager.WIFI_MODE_FULL_HIGH_PERF
                    }
                wifiLock = wifi?.createWifiLock(mode, TAG_PREFIX)?.apply { acquire() }
            }.onFailure {
                wifiLockUnavailable = true
                Log.w(TAG, "WifiLock 获取失败（缺 ACCESS_WIFI_STATE/CHANGE_WIFI_STATE 或 ROM 拒绝），后续跳过", it)
            }
        }
    }

    @Synchronized
    fun release() {
        wakeLock?.let { lock -> if (lock.isHeld) lock.release() }
        wakeLock = null
        wifiLock?.let { lock -> if (lock.isHeld) lock.release() }
        wifiLock = null
    }
}
