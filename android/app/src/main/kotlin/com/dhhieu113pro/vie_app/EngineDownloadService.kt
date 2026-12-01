package com.dhhieu113pro.vie_app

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
    private var serviceStartId = 0
    private var foregroundId: Int? = null
    private var initializing = false
    private var workerReady = false
    private val notifications get() = getSystemService(NotificationManager::class.java)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        serviceStartId = startId
        val job = jobs[intent?.getStringExtra(MODEL_ID)]
        if (intent?.action == CANCEL) {
            if (job?.active == true) cancelWork(job)
            stopIfIdle()
            return START_NOT_STICKY
        }
        if (job == null) {
            stopIfIdle()
            return START_NOT_STICKY
        }
        instance = this
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.engine_download_channel), NotificationManager.IMPORTANCE_LOW)
            )
        }
        val foreground = jobs.values.firstOrNull { it.active } ?: job
        promote(foreground)
        if (!foreground.active) {
            stopIfIdle()
            return START_NOT_STICKY
        }
        if (job.active && foreground !== job) notifications.notify(job.notificationId, notification(job))
        if (workerReady) dispatch(job) else initializeWorker()
        return START_NOT_STICKY
    }

    private fun promote(job: Download) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(job.notificationId, notification(job), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(job.notificationId, notification(job))
        }
        foregroundId = job.notificationId
    }

    private fun initializeWorker() {
        if (initializing) return
        initializing = true
        handler.postDelayed({
            if (instance === this && !workerReady) failActiveJobs("Download worker did not start")
        }, 30_000)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationCompleteAsync(applicationContext, null, handler) {
            if (instance !== this) return@ensureInitializationCompleteAsync
            try {
                val flutter = FlutterEngine(this, null, false)
                engine = flutter
                worker = MethodChannel(flutter.dartExecutor.binaryMessenger, "vieneu/engine-download-worker").apply {
                    setMethodCallHandler { call, result ->
                        when (call.method) {
                            "ready" -> {
                                result.success(null)
                                workerReady = true
                                jobs.values.toList().forEach(::dispatch)
                            }
                            "progress" -> {
                                val values = call.arguments as? Map<*, *>
                                val job = jobs[values?.get("model_id") as? String]
                                result.success(null)
                                if (values != null && job?.active == true && job.dispatched) {
                                    job.status = values.entries.associate { it.key.toString() to it.value }
                                    if (job.active) {
                                        notifications.notify(job.notificationId, notification(job))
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
                failActiveJobs(error.message ?: "Download worker unavailable")
            }
        }
    }

    private fun dispatch(job: Download) {
        if (!job.active || job.dispatched) return
        job.dispatched = true
        val arguments = mapOf(
            "root" to job.root,
            "cache" to File(filesDir, "engine-downloads").path,
            "model_id" to job.id
        )
        worker?.invokeMethod("start", arguments, object : MethodChannel.Result {
            override fun success(result: Any?) = Unit
            override fun error(code: String, message: String?, details: Any?) {
                fail(job, message ?: code)
            }
            override fun notImplemented() = fail(job, "Download worker unavailable")
        })
    }

    private fun cancelWork(job: Download) {
        if (job.cancelling) return
        job.cancelling = true
        if (job.dispatched) {
            worker?.invokeMethod("cancel", job.id)
        } else {
            job.status = mapOf("state" to "cancelled")
            finish(job)
        }
    }

    private fun failActiveJobs(message: String) {
        jobs.values.filter { it.active }.forEach { fail(it, message) }
    }

    private fun fail(job: Download, message: String) {
        if (instance !== this || jobs[job.id] !== job || !job.active) return
        job.status = mapOf("state" to "error", "message" to message)
        finish(job)
    }

    private fun finish(job: Download) {
        if (foregroundId == job.notificationId) {
            val next = jobs.values.firstOrNull { it.active }
            if (next != null) promote(next) else removeForeground()
        }
        if (job.state == "ready" || job.state == "error") {
            notifications.notify(job.notificationId, notification(job))
        } else {
            notifications.cancel(job.notificationId)
        }
        if (job.state == "ready") onInstalled?.invoke(job.id)
        stopIfIdle()
    }

    private fun removeForeground() {
        if (foregroundId == null) return
        stopForeground(STOP_FOREGROUND_REMOVE)
        foregroundId = null
    }

    private fun stopIfIdle() {
        if (jobs.values.any { it.active }) return
        removeForeground()
        if (stopSelfResult(serviceStartId) && instance === this) instance = null
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        failActiveJobs("Android paused the download")
        stopIfIdle()
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
            for (job in jobs.values.filter { it.active }) {
                job.status = job.status + ("state" to "cancelled")
                notifications.cancel(job.notificationId)
            }
        }
        handler.removeCallbacksAndMessages(null)
        worker?.setMethodCallHandler(null)
        worker = null
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    private fun notification(job: Download): Notification {
        val open = PendingIntent.getActivity(
            this, job.notificationId, Intent(this, MainActivity::class.java).setAction(OPEN)
                .putExtra(MODEL_ID, job.id)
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
                this, job.notificationId, Intent(this, EngineDownloadService::class.java).setAction(CANCEL)
                    .putExtra(MODEL_ID, job.id),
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
        val notificationId = id.hashCode()
        var dispatched = false
        var cancelling = false
        var status: Map<String, Any?> = mapOf("state" to "downloading")
        val state get() = status["state"] as String
        val active get() = state == "downloading" || state == "applying"
        val percent get() = (status["percent"] as? Number)?.toInt() ?: 0
    }

    companion object {
        const val OPEN = "com.dhhieu113pro.vie_app.OPEN_ENGINE_DOWNLOAD"
        private const val CANCEL = "com.dhhieu113pro.vie_app.CANCEL_ENGINE_DOWNLOAD"
        private const val CHANNEL = "engine_downloads"
        const val MODEL_ID = "model_id"
        private val jobs = mutableMapOf<String, Download>()
        private var instance: EngineDownloadService? = null
        var onInstalled: ((String) -> Unit)? = null

        fun start(context: Context, root: String, id: String, label: String) {
            val previous = jobs[id]
            if (previous?.active == true || previous?.state == "ready") return
            val job = Download(root, id, label)
            jobs[id] = job
            try {
                val intent = Intent(context, EngineDownloadService::class.java).putExtra(MODEL_ID, id)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (error: RuntimeException) {
                if (previous == null) jobs.remove(id) else jobs[id] = previous
                throw error
            }
        }

        fun status(id: String) = jobs[id]?.status

        fun pending() = (jobs.values.lastOrNull { it.active }
            ?: jobs.values.lastOrNull { it.state == "ready" || it.state == "error" })?.id

        fun acknowledge(context: Context, id: String) {
            val job = jobs[id]?.takeIf { it.state == "ready" } ?: return
            jobs.remove(id)
            context.getSystemService(NotificationManager::class.java).cancel(job.notificationId)
        }

        fun cancel(id: String) {
            val job = jobs[id]?.takeIf { it.active } ?: return
            val service = instance
            if (service != null) {
                service.cancelWork(job)
            } else {
                job.status = mapOf("state" to "cancelled")
            }
        }
    }
}
