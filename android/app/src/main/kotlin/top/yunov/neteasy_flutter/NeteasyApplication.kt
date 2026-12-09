package top.yunov.neteasy_flutter

import android.app.Application
import android.util.Log
import top.yunov.neteasy.bridge.BackendService

/**
 * 进程启动时拉起本地 Rust 后端（neteasy-backend）。
 *
 * 后端监听系统分配的空闲端口（见 `bridge/BackendLauncher.kt`），Flutter 侧启动后
 * 通过 MethodChannel 取回实际端口再拼 baseUrl，不再依赖写死的 19800。
 */
class NeteasyApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        runCatching { BackendService.start(this) }
            .onFailure { Log.e("NeteasyApplication", "拉起后端服务失败", it) }
    }
}
