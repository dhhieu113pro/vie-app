package com.dhhieu113pro.vie_app

import android.app.NotificationManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.system.Os
import android.util.Log
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.ryanheise.audioservice.AudioService
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val audioExport = AudioExport(this)
    private val notificationPermission = NotificationPermission(this)
    private var downloadChannel: MethodChannel? = null
    private var playbackLaunchChannel: MethodChannel? = null
    private var playerRequested = false
    private var openedFromPlaybackNotification = false
    private val engineInstalledListener: (String) -> Unit = { id ->
        downloadChannel?.invokeMethod("engineInstalled", id)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        notificationPermission.onResult(requestCode, results)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        audioExport.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        notificationPermission.cancel()
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // AudioService can reuse the Dart engine when a new activity reopens
        // during playback. Let Android/Flutter release the splash on draw,
        // without waiting for Dart startup to run in that engine again.
        installSplashScreen()
        openedFromPlaybackNotification = isPlaybackNotification(intent)
        playerRequested = openedFromPlaybackNotification
        Log.d("VieReopenSmoke", "onCreate: notification=$openedFromPlaybackNotification mode=${getRenderMode()}")
        prepareNativeReader()
        super.onCreate(savedInstanceState)
        if (playerRequested) playbackLaunchChannel?.invokeMethod("playerRequested", null)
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

    // A media tap can attach a new Activity to AudioService's running engine.
    // On that path, use a fresh TextureView rather than gating the Activity on
    // a SurfaceView's first Android draw. Ordinary launches keep the default.
    override fun getRenderMode(): RenderMode =
        if (openedFromPlaybackNotification) RenderMode.texture else super.getRenderMode()

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        Log.d("VieReopenSmoke", "Flutter displayed a frame: notification=$openedFromPlaybackNotification")
    }

    private fun prepareNativeReader() {
        val installed = File(filesDir, "vieneu-models")
        for (name in listOf(
            "kokoro", "supertonic", "vieneu_turbo", "vieneu_nano",
            "moss_onnx", "voices", "sea_g2p.bin"
        )) {
            val source = File(codeCacheDir, name)
            val target = File(installed, name)
            if (source.exists() && !target.exists() &&
                (!installed.isDirectory && !installed.mkdirs() || !source.renameTo(target))) {
                Log.w("VieNeu", "Could not migrate model asset: $name")
            }
        }
        val native = File(applicationInfo.nativeLibraryDir)
        val g2p = File(native, "libsea_g2p_rs.so")
        if (g2p.isFile) Os.setenv("SEA_G2P_LIB", g2p.absolutePath, true)
        Os.setenv("ORT_DYLIB_PATH", File(native, "libonnxruntime.so").absolutePath, true)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (isPlaybackNotification(intent)) {
            playerRequested = true
            playbackLaunchChannel?.invokeMethod("playerRequested", null)
        }
        if (intent.action == EngineDownloadService.OPEN) {
            downloadChannel?.invokeMethod("openDownload", intent.getStringExtra(EngineDownloadService.MODEL_ID))
        }
    }

    private fun isPlaybackNotification(intent: Intent?): Boolean =
        intent != null && intent.action == AudioService.NOTIFICATION_CLICK_ACTION &&
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (EngineDownloadService.onInstalled === engineInstalledListener) {
            EngineDownloadService.onInstalled = null
        }
        downloadChannel?.setMethodCallHandler(null)
        downloadChannel = null
        playbackLaunchChannel?.setMethodCallHandler(null)
        playbackLaunchChannel = null
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/permissions")
            .setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        playbackLaunchChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "vieneu/playback-launch"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takePending") {
                    val requested = playerRequested
                    playerRequested = false
                    Log.d("VieReopenSmoke", "consuming notification tap: $requested")
                    result.success(requested)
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
                    "pending" -> {
                        val requested = intent.getStringExtra(EngineDownloadService.MODEL_ID)
                        intent.removeExtra(EngineDownloadService.MODEL_ID)
                        result.success(requested ?: EngineDownloadService.pending())
                    }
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vieneu/permissions")
            .setMethodCallHandler(notificationPermission::handle)
    }
}
