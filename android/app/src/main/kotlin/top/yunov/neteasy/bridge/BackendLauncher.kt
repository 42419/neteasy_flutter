package top.yunov.neteasy.bridge

import android.content.Context
import android.util.Log
import java.io.File
import top.yunov.neteasy.RustBackend

/**
 * 内嵌后端的启动入口与端口持有者。
 *
 * 端口一律传 [RANDOM_PORT] 交给系统分配。原先固定监听 19800，只要该端口被任何进程占住
 * ——旧版残留的后端、并存的另一个安装包（debug 包带 `applicationIdSuffix = ".debug"`，
 * 与 release 包可以同时装）、别的应用——后端就绑定失败，App 整个不可用。
 * 随机端口把这个失败面消掉。
 *
 * 代价是端口每次启动都变（进程存活期间不变），所以由 Dart 侧通过 MethodChannel
 * 取回实际端口后再拼 baseUrl，见 `lib/api/backend_launcher.dart`。
 *
 * 后端跑在 App 进程的普通线程里，**不再用前台服务**：那样会在通知栏常驻一条
 * 「后端运行中」的通知，而进程被系统回收时后端照样一起结束，这条通知没有换来任何保护
 * （后台播放由 audio_service 自己的前台服务保活）。
 *
 * 启动是幂等的：JNI 在已有实例时直接返回当前端口，重复调用只会起一个后端。
 */
object BackendLauncher {
    private const val TAG = "BackendLauncher"

    /** 0 = 让系统分配空闲端口 */
    const val RANDOM_PORT = 0

    /**
     * 旧版 .so（≤ v0.8.x）只认固定端口，且 JNI `start` 返回的是 Boolean：
     * 传 [RANDOM_PORT] 会被它判成非法参数直接失败。
     */
    private const val LEGACY_PORT = 19800

    /** 后端数据目录名；存设备 ID 等运行必需的状态，清理缓存时要跳过 */
    const val DATA_DIR_NAME = "neteasy-backend"

    @Volatile
    private var runningPort: Int = 0

    /** 串行化启动：JNI 侧虽然也有一把锁，这里避免重复建目录、重复打日志 */
    private val lock = Any()

    /**
     * 启动后端并返回实际监听端口，0 表示失败。
     *
     * 会阻塞到端口绑定完成（JNI 最多等 5 秒），调用方必须在后台线程执行。
     */
    fun startBlocking(context: Context): Int {
        synchronized(lock) {
            if (runningPort > 0 && isAlive()) {
                return runningPort
            }
            val dataDir = File(context.filesDir, DATA_DIR_NAME).apply { mkdirs() }
            var port = startRaw(dataDir, RANDOM_PORT)
            if (port <= 1) {
                // 兼容旧库：它把成功编成 Boolean（true → 1）并只监听 LEGACY_PORT。
                // 新库走到这里说明随机端口没绑上，换成固定端口再试一次也不会更糟。
                port = if (startRaw(dataDir, LEGACY_PORT) >= 1) LEGACY_PORT else 0
            }
            runningPort = if (port > 0) port else 0
            if (runningPort > 0) {
                Log.i(TAG, "内嵌后端已监听 127.0.0.1:$runningPort")
            } else {
                Log.e(TAG, "内嵌后端启动失败（返回端口 $port）")
            }
            return runningPort
        }
    }

    /** 启动一次，返回 JNI 的原始返回值（新库=端口，旧库=1/0，失败=0）。 */
    private fun startRaw(
        dataDir: File,
        port: Int,
    ): Int =
        runCatching { RustBackend.start(dataDir.absolutePath, port) }
            .onFailure { Log.e(TAG, "启动内嵌后端失败（port=$port）", it) }
            .getOrDefault(0)

    /** 正在监听的端口；后端已退出时返回 0。 */
    fun currentPort(): Int {
        if (runningPort <= 0) {
            return 0
        }
        if (!isAlive()) {
            runningPort = 0
        }
        return runningPort
    }

    private fun isAlive(): Boolean =
        runCatching { RustBackend.isRunning() }.getOrDefault(false)
}
