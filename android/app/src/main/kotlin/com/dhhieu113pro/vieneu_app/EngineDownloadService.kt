package com.dhhieu113pro.vieneu_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.File

class EngineDownloadService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var worker: MethodChannel? = null
    private var activeJob: Download? = null
    private var serviceStartId = 0
    private var workerStarted = false
    private var cancelled = false
    private val notifications get() = getSystemService(NotificationManager::class.java)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == CANCEL) {
            serviceStartId = startId
            if (activeJob?.active == true) cancelWork() else stopSelf(startId)
            return START_NOT_STICKY
        }
        val job = current ?: run {
            stopSelf()
            return START_NOT_STICKY
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.engine_download_channel), NotificationManager.IMPORTANCE_LOW)
            )
        }
        val progress = notification(job)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION, progress, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIFICATION, progress)
        }
        if (activeJob === job) return START_NOT_STICKY
        if (!job.active) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
            return START_NOT_STICKY
        }
        closeWorker()
        activeJob = job
        serviceStartId = startId
        workerStarted = false
        cancelled = false
        instance = this
        handler.postDelayed({
            if (activeJob === job && job.active && !workerStarted) {
                fail(job, "Download worker did not start")
            }
        }, 30_000)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationCompleteAsync(applicationContext, null, handler) {
            if (activeJob !== job || !job.active || cancelled) return@ensureInitializationCompleteAsync
            try {
                val flutter = FlutterEngine(this, null, false)
                engine = flutter
                worker = MethodChannel(flutter.dartExecutor.binaryMessenger, "vieneu/engine-download-worker").apply {
                    setMethodCallHandler { call, result ->
                        when (call.method) {
                            "ready" -> {
                                result.success(null)
                                workerStarted = true
                                val arguments = mapOf(
                                    "root" to job.root,
                                    "cache" to File(filesDir, "engine-downloads").path,
                                    "model_id" to job.id
                                )
                                invokeMethod("start", arguments, object : MethodChannel.Result {
                                    override fun success(result: Any?) = Unit
                                    override fun error(code: String, message: String?, details: Any?) {
                                        fail(job, message ?: code)
                                    }
                                    override fun notImplemented() = fail(job, "Download worker unavailable")
                                })
                            }
                            "progress" -> {
                                val values = call.arguments as? Map<*, *>
                                result.success(null)
                                if (values != null && activeJob === job && job.active) {
                                    job.status = values.entries.associate { it.key.toString() to it.value }
                                    if (job.active) {
                                        notifications.notify(NOTIFICATION, notification(job))
                                    } else {
                                        finish(job)
                                    }
                                }
                            }
                            else -> result.notImplemented()
                        }
                    }
                }
                flutter.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "engineDownloadBackground")
                )
            } catch (error: RuntimeException) {
                fail(job, error.message ?: "Download worker unavailable")
            }
        }
        return START_NOT_STICKY
    }

    private fun cancelWork() {
        val job = activeJob?.takeIf { it.active } ?: return
        if (cancelled) return
        cancelled = true
        if (workerStarted) {
            worker?.invokeMethod("cancel", null)
        } else {
            job.status = mapOf("state" to "cancelled")
            finish(job)
        }
    }

    private fun fail(job: Download, message: String) {
        job.status = mapOf("state" to "error", "message" to message)
        finish(job)
    }

    private fun finish(job: Download) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        if (job.state == "ready" || job.state == "error") {
            notifications.notify(NOTIFICATION, notification(job))
        }
        if (job.state == "ready") onInstalled?.invoke(job.id)
        stopSelf(serviceStartId)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        activeJob?.takeIf { it.active }?.let { fail(it, "Android paused the download") }
        stopSelf()
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        handler.removeCallbacksAndMessages(null)
        activeJob?.takeIf { it.active }?.status = mapOf("state" to "cancelled")
        activeJob = null
        closeWorker()
        super.onDestroy()
    }

    private fun closeWorker() {
        worker?.setMethodCallHandler(null)
        worker = null
        engine?.destroy()
        engine = null
    }

    private fun notification(job: Download): Notification {
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).setAction(OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val text = when (job.state) {
            "ready" -> getString(R.string.engine_download_ready)
            "error" -> getString(R.string.engine_download_failed)
            else -> when (job.status["phase"]) {
                "extracting" -> getString(R.string.engine_download_extracting)
                "verifying" -> getString(R.string.engine_download_verifying)
                else -> getString(R.string.engine_download_percent, job.percent)
            }
        }
        builder.setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(job.label)
            .setContentText(text)
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setOngoing(job.active)
            .setAutoCancel(!job.active)
        if (job.active) {
            val cancel = PendingIntent.getService(
                this, 0, Intent(this, EngineDownloadService::class.java).setAction(CANCEL),
                PendingIntent.FLAG_IMMUTABLE
            )
            builder.setProgress(100, job.percent, job.state == "applying")
            builder.addAction(Notification.Action.Builder(
                null, getString(R.string.engine_download_cancel), cancel
            ).build())
        }
        return builder.build()
    }

    private class Download(val root: String, val id: String, val label: String) {
        var status: Map<String, Any?> = mapOf("state" to "downloading")
        val state get() = status["state"] as String
        val active get() = state == "downloading" || state == "applying"
        val percent get() = (status["percent"] as? Number)?.toInt() ?: 0
    }

    companion object {
        const val OPEN = "com.dhhieu113pro.vieneu_app.OPEN_ENGINE_DOWNLOAD"
        private const val CANCEL = "com.dhhieu113pro.vieneu_app.CANCEL_ENGINE_DOWNLOAD"
        private const val CHANNEL = "engine_downloads"
        private const val NOTIFICATION = 2021
        private var current: Download? = null
        private var instance: EngineDownloadService? = null
        var onInstalled: ((String) -> Unit)? = null

        fun start(context: Context, root: String, id: String, label: String): Boolean {
            val existing = current
            if (existing != null && (existing.active || (existing.id == id && existing.state == "ready"))) {
                check(existing.id == id) { "Another engine download is running" }
                return false
            }
            val job = Download(root, id, label)
            current = job
            try {
                val intent = Intent(context, EngineDownloadService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (error: RuntimeException) {
                current = null
                throw error
            }
            return true
        }

        fun status(id: String) = current?.takeIf { it.id == id }?.status

        fun pending() = current?.takeIf { it.state != "cancelled" }?.id

        fun acknowledge(context: Context, id: String) {
            if (current?.let { it.id == id && it.state == "ready" } == true) {
                current = null
                context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION)
            }
        }

        fun cancel(id: String) {
            val job = current?.takeIf { it.id == id && it.active } ?: return
            val service = instance
            if (service != null && service.activeJob === job) {
                service.cancelWork()
            } else {
                job.status = mapOf("state" to "cancelled")
            }
        }
    }
}
