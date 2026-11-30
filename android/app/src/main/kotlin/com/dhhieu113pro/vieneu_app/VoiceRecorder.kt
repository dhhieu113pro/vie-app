package com.dhhieu113pro.vieneu_app

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.net.Uri
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CompletableFuture

internal class VoiceRecorder(private val activity: Activity) {
    private class Capture(val file: File) {
        @Volatile var stop = false
        val done = CompletableFuture<File>()
    }

    private var capture: Capture? = null
    private var pendingPermission: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                if (pendingPermission != null || capture != null) {
                    result.error("busy", "Microphone is already in use", null)
                } else if (hasPermission()) {
                    start(result)
                } else {
                    pendingPermission = result
                    try {
                        activity.requestPermissions(
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            REQUEST_MIC,
                        )
                    } catch (error: ActivityNotFoundException) {
                        pendingPermission = null
                        Log.w(TAG, "Microphone permission prompt unavailable", error)
                        result.success(false)
                    }
                }
            }
            "stop" -> {
                val current = capture
                if (current == null) {
                    result.error("stopped", "Recording was interrupted", null)
                    return
                }
                current.stop = true
                current.done.whenComplete { file, error ->
                    activity.runOnUiThread {
                        if (capture === current) capture = null
                        if (error == null) result.success(file.absolutePath)
                        else result.error("recording", error.message, null)
                    }
                }
            }
            "openAppSettings" -> {
                val settings = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.fromParts("package", activity.packageName, null))
                try {
                    activity.startActivity(settings)
                    result.success(null)
                } catch (error: ActivityNotFoundException) {
                    result.error("settings_unavailable", error.message, null)
                }
            }
            "cancel" -> {
                cancel()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasPermission() =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    fun onPermissionResult(code: Int) {
        if (code != REQUEST_MIC) return
        val result = pendingPermission ?: return
        pendingPermission = null
        if (hasPermission()) start(result) else result.success(false)
    }

    fun cancel() {
        pendingPermission?.success(false)
        pendingPermission = null
        cancelCapture()
    }

    fun cancelCapture() {
        val current = capture ?: return
        capture = null
        current.stop = true
        current.done.whenComplete { _, _ -> current.file.delete() }
    }

    private fun start(result: MethodChannel.Result) {
        try {
            val current = Capture(File.createTempFile("clone-reference-", ".wav", activity.cacheDir))
            capture = current
            Thread({ record(current) }, "huhi-microphone").start()
            result.success(true)
        } catch (error: Exception) {
            cancel()
            result.error("recording", error.message, null)
        }
    }

    private fun record(current: Capture) {
        try {
            val format = AudioFormat.ENCODING_PCM_16BIT
            val channel = AudioFormat.CHANNEL_IN_MONO
            val capacity = AudioRecord.getMinBufferSize(RATE, channel, format)
            check(capacity > 0) { "PCM audio capture is unavailable" }
            val recorder = AudioRecord(MediaRecorder.AudioSource.MIC, RATE, channel, format, capacity)
            try {
                check(recorder.state == AudioRecord.STATE_INITIALIZED) { "Could not open the microphone" }
                recorder.startRecording()
                RandomAccessFile(current.file, "rw").use { out ->
                    out.seek(44)
                    val samples = ShortArray(1600)
                    val buffer = ByteBuffer.allocate(samples.size * 2).order(ByteOrder.LITTLE_ENDIAN)
                    var size = 0
                    while (!current.stop && size < MAX_BYTES) {
                        val read = recorder.read(samples, 0, minOf(samples.size, (MAX_BYTES - size) / 2))
                        check(read >= 0) { "Reading the microphone failed" }
                        buffer.asShortBuffer().put(samples, 0, read)
                        out.write(buffer.array(), 0, read * 2)
                        size += read * 2
                    }
                    check(size > 0) { "Recording is empty" }
                    out.seek(0)
                    out.write(wavHeader(size))
                }
            } finally {
                recorder.release()
            }
            current.done.complete(current.file)
        } catch (error: Exception) {
            current.file.delete()
            current.done.completeExceptionally(error)
        }
    }

    private fun wavHeader(size: Int): ByteArray = ByteBuffer.allocate(44)
        .order(ByteOrder.LITTLE_ENDIAN)
        .put("RIFF".toByteArray()).putInt(36 + size).put("WAVE".toByteArray())
        .put("fmt ".toByteArray()).putInt(16).putShort(1).putShort(1)
        .putInt(RATE).putInt(2 * RATE).putShort(2).putShort(16)
        .put("data".toByteArray()).putInt(size).array()

    companion object {
        private const val TAG = "VieNeu"
        private const val REQUEST_MIC = 412
        private const val RATE = 16000
        private const val MAX_BYTES = 8 * RATE * 2
    }
}
