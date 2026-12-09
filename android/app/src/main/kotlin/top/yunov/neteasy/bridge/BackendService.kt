package top.yunov.neteasy.bridge

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * 前台服务：运行内嵌的 Rust 后端（neteasy-backend）。
 *
 * - 端口交给 [BackendLauncher] 决定（系统分配的空闲端口），绑定成功后才返回
 * - 实际端口写进通知文本，方便对照 logcat 与外部工具
 * - 设备 ID / xeapi 公钥 / 游客 token 缓存在 filesDir/neteasy-backend，热启动即刻可用
 *
 * 来源：`D:/Documents/AndroidProjects/neteasy`（Kotlin 版）的
 * `top/yunov/neteasy/bridge/BackendService.kt`。改动：去掉旧版 Node 后端的残留清理逻辑，
 * 新增 [start] 供 Application 调用，通知图标改用 applicationInfo.icon（新工程的 R 在另一个包）。
 */
class BackendService : Service() {
    companion object {
        private const val TAG = "BackendService"
        private const val CHANNEL_ID = "backend_service"

        /** 通知 id，与端口无关（端口是系统分配的，见 [BackendLauncher]） */
        private const val NOTIF_ID = 19800

        /** 拉起后端服务。Android 8+ 必须走 startForegroundService。 */
        fun start(context: Context) {
            val intent = Intent(context, BackendService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        Log.i(TAG, "BackendService onCreate")
        ensureChannel()
        // Android 要求 startForegroundService 之后 5 秒内必须 startForeground，
        // 而此刻端口还没绑定，先挂「启动中」的通知，拿到端口后再更新文本。
        startAsForeground(port = 0)
        Thread {
            val port = BackendLauncher.startBlocking(applicationContext)
            if (port > 0) {
                Log.i(TAG, "后端已启动（http://127.0.0.1:$port）")
            } else {
                Log.e(TAG, "后端启动失败，详见 neteasy-backend 日志")
            }
            mainHandler.post { startAsForeground(port) }
        }.start()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        Log.i(TAG, "BackendService onDestroy（后端线程不受服务生命周期管理，进程存活时仍会运行）")
        super.onDestroy()
    }

    private fun ensureChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "neteasy 后端服务", NotificationManager.IMPORTANCE_LOW).apply {
                description = "运行本地后端（127.0.0.1）"
            }
        )
    }

    /** [port] 为 0 表示还在启动中。 */
    private fun startAsForeground(port: Int) {
        val text =
            if (port > 0) {
                "后端运行中（http://127.0.0.1:$port）"
            } else {
                "后端启动中…"
            }
        val notification: Notification =
            NotificationCompat
                .Builder(this, CHANNEL_ID)
                .setContentTitle("neteasy 后端服务")
                .setContentText(text)
                .setSmallIcon(applicationInfo.icon)
                .setOngoing(true)
                .build()
        try {
            ServiceCompat.startForeground(
                this,
                NOTIF_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } catch (e: RuntimeException) {
            // Android 12+ 或国产 ROM 可能限制后台启动前台服务。
            // 降级处理：后端照常启动，仅无前台通知。
            Log.w(TAG, "startForeground 失败（降级：后端仍将启动）", e)
        }
    }
}
