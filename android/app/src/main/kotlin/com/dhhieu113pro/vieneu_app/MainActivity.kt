package com.dhhieu113pro.vieneu_app

import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.system.ErrnoException
import android.system.Os
import android.util.Log
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val audioExport = AudioExport(this)
    private val recorder = VoiceRecorder(this)
    private val notificationPermission = NotificationPermission(this)
    private var downloadChannel: MethodChannel? = null
    private var startupChannel: MethodChannel? = null
    @Volatile private var startupComplete = false
    private val engineInstalledListener: (String) -> Unit = { id ->
        downloadChannel?.invokeMethod("engineInstalled", id)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        recorder.onPermissionResult(requestCode)
        notificationPermission.onResult(requestCode, results)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        audioExport.onActivityResult(requestCode, resultCode, data)
    }

    override fun onStop() {
        recorder.cancelCapture()
        super.onStop()
    }

    override fun onDestroy() {
        recorder.cancel()
        notificationPermission.cancel()
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val splashScreen = installSplashScreen()
        splashScreen.setKeepOnScreenCondition { !startupComplete }
        prepareNativeReader()
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notifications = getSystemService(NotificationManager::class.java)
            notifications.deleteNotificationChannel("vtts-server")
            // audio_service only sets the name when it creates the channel.
            notifications.getNotificationChannel("$packageName.playback")?.let { channel ->
                channel.name = getString(R.string.playback_channel)
                notifications.createNotificationChannel(channel)
            }
        }
    }

    private fun prepareNativeReader() {
        // Flutter's Directory.current resolves to code_cache on Android; that
        // is where the first-run downloader writes supertonic/.
        val models = codeCacheDir
        val installed = File(filesDir, "vieneu-models")
        // Keep voice packs in app files even when Android clears code_cache.
        val cachedVoices = File(models, "voices")
        val installedVoices = File(installed, "voices")
        if (!installedVoices.exists()) {
            if (cachedVoices.isDirectory) {
                installed.mkdirs()
                cachedVoices.renameTo(installedVoices)
            } else if (!cachedVoices.exists()) {
                installedVoices.mkdirs()
            }
        }
        for (name in listOf(
            "kokoro", "supertonic", "vieneu_turbo", "vieneu_nano",
            "moss_onnx", "voices", "sea_g2p.bin"
        )) {
            val source = File(installed, name)
            val target = File(models, name)
            if (source.exists() && !target.exists()) {
                try {
                    Os.symlink(source.absolutePath, target.absolutePath)
                } catch (error: ErrnoException) {
                    if (!target.exists()) Log.w("VieNeu", "Linking model asset: $name", error)
                }
            }
        }
        val native = File(applicationInfo.nativeLibraryDir)
        val g2p = File(native, "libsea_g2p_rs.so")
        if (g2p.isFile) Os.setenv("SEA_G2P_LIB", g2p.absolutePath, true)
        Os.setenv("ORT_DYLIB_PATH", File(native, "libonnxruntime.so").absolutePath, true)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == EngineDownloadService.OPEN) {
            downloadChannel?.invokeMethod("openDownload", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (EngineDownloadService.onInstalled === engineInstalledListener) {
            EngineDownloadService.onInstalled = null
        }
        downloadChannel?.setMethodCallHandler(null)
        downloadChannel = null
        startupChannel?.setMethodCallHandler(null)
        startupChannel = null
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/permissions")
            .setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        startupChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/startup").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "complete") {
                    startupComplete = true
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/audio-export")
            .setMethodCallHandler(audioExport::handle)
        downloadChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/engine-download").apply {
            setMethodCallHandler { call, result ->
                val id = call.arguments as? String ?: call.argument<String>("model_id").orEmpty()
                when (call.method) {
                    "start" -> {
                        try {
                            val root = requireNotNull(call.argument<String>("root"))
                            val label = requireNotNull(call.argument<String>("label"))
                            EngineDownloadService.start(this@MainActivity, root, id, label)
                            result.success(null)
                        } catch (error: RuntimeException) {
                            result.error("start_failed", error.message, null)
                        }
                    }
                    "status" -> result.success(EngineDownloadService.status(id))
                    "pending" -> result.success(EngineDownloadService.pending())
                    "acknowledge" -> {
                        EngineDownloadService.acknowledge(this@MainActivity, id)
                        result.success(null)
                    }
                    "cancel" -> {
                        EngineDownloadService.cancel(id)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        EngineDownloadService.onInstalled = engineInstalledListener
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/recording")
            .setMethodCallHandler(recorder::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/permissions")
            .setMethodCallHandler(notificationPermission::handle)
    }
}
