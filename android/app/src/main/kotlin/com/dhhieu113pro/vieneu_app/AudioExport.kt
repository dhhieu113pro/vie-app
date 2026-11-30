package com.dhhieu113pro.vieneu_app

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class AudioExport(private val activity: Activity) {
    private data class FilePicker(val files: List<File>, val result: MethodChannel.Result)
    private var picker: FilePicker? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prepare" -> runInBackground(result) {
                val title = requireNotNull(call.argument<String>("title"))
                val paragraphs = requireNotNull(call.argument<List<List<String>>>("paragraphs"))
                val recording = call.argument<String>("recording")?.let(::File)
                val rate = requireNotNull(call.argument<Double>("rate")).toFloat()
                val pause = requireNotNull(call.argument<Int>("pauseSeconds"))
                val separate = call.argument<Boolean>("separate") == true
                val folder = File.createTempFile("audio-export-", null, activity.cacheDir)
                check(folder.delete() && folder.mkdir()) { "Cannot create export directory" }
                try {
                    val name = title.replace(Regex("""[\\/:*?"<>|\p{Cc}]"""), "_")
                        .trim().take(60).trimEnd('.', ' ').ifEmpty { "VieNeu" }
                    val files = when {
                        recording != null -> {
                            val extension = if (recording.extension.equals("mp3", true)) "mp3" else "wav"
                            listOf(recording.copyTo(File(folder, "$name.$extension")))
                        }
                        separate -> paragraphs.mapIndexed { index, sections ->
                            File(folder, "$name - ${(index + 1).toString().padStart(3, '0')}.wav")
                                .also { renderWav(it, listOf(sections), rate, 0) }
                        }
                        else -> listOf(File(folder, "$name.wav").also {
                            renderWav(it, paragraphs, rate, pause)
                        })
                    }
                    files.map { it.path }
                } catch (error: Exception) {
                    folder.deleteRecursively()
                    throw error
                }
            }
            "save" -> {
                val files = call.argument<List<String>>("paths").orEmpty().map(::File)
                if (files.isEmpty()) {
                    result.error("export_failed", "No audio files", null)
                    return
                }
                when (call.argument<String>("destination")) {
                    "files" -> openFilesPicker(files, result)
                    "library" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        runInBackground(result) { saveToLibrary(files) }
                    } else {
                        result.error("export_failed", "Audio library export requires Android 10", null)
                    }
                    else -> result.notImplemented()
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun openFilesPicker(files: List<File>, result: MethodChannel.Result) {
        if (picker != null) {
            result.error("export_failed", "A file picker is already open", null)
            return
        }
        val single = files.singleOrNull()
        val intent = if (single != null) {
            Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType(mimeType(single))
                .putExtra(Intent.EXTRA_TITLE, single.name)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        }
        try {
            picker = FilePicker(files, result)
            activity.startActivityForResult(intent, PICK_EXPORT_LOCATION)
        } catch (error: RuntimeException) {
            picker = null
            result.error("export_failed", error.message, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_EXPORT_LOCATION) return
        val pending = picker ?: return
        picker = null
        val location = data?.data
        if (resultCode != Activity.RESULT_OK || location == null) {
            pending.result.success(false)
            return
        }
        runInBackground(pending.result) {
            val resolver = activity.contentResolver
            val single = pending.files.singleOrNull()
            val created = mutableListOf<Uri>()
            try {
                if (single != null) {
                    created.add(location)
                    writeToUri(single, location)
                } else {
                    val directory = DocumentsContract.buildDocumentUriUsingTree(
                        location, DocumentsContract.getTreeDocumentId(location),
                    )
                    for (file in pending.files) {
                        val uri = checkNotNull(DocumentsContract.createDocument(
                            resolver, directory, mimeType(file), file.name,
                        ))
                        created.add(uri)
                        writeToUri(file, uri)
                    }
                }
                true
            } catch (error: Exception) {
                created.forEach { runCatching { DocumentsContract.deleteDocument(resolver, it) } }
                throw error
            }
        }
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.Q)
    private fun saveToLibrary(files: List<File>): Boolean {
        val resolver = activity.contentResolver
        val created = mutableListOf<Uri>()
        try {
            for (file in files) {
                val item = ContentValues().apply {
                    put(MediaStore.Audio.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Audio.Media.TITLE, file.nameWithoutExtension)
                    put(MediaStore.Audio.Media.MIME_TYPE, mimeType(file))
                    put(MediaStore.Audio.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MUSIC}/VieNeu")
                    put(MediaStore.Audio.Media.IS_MUSIC, 1)
                    put(MediaStore.Audio.Media.IS_PENDING, 1)
                }
                val uri = checkNotNull(resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, item))
                created.add(uri)
                writeToUri(file, uri)
            }
            val complete = ContentValues().apply { put(MediaStore.Audio.Media.IS_PENDING, 0) }
            created.forEach { check(resolver.update(it, complete, null, null) == 1) }
            return true
        } catch (error: Exception) {
            created.forEach { runCatching { resolver.delete(it, null, null) } }
            throw error
        }
    }

    private fun writeToUri(file: File, uri: Uri) {
        checkNotNull(activity.contentResolver.openOutputStream(uri)).use { output ->
            file.inputStream().use { input -> input.copyTo(output) }
        }
    }

    private fun mimeType(file: File) = if (file.extension == "mp3") "audio/mpeg" else "audio/wav"

    private fun runInBackground(result: MethodChannel.Result, block: () -> Any) {
        Thread {
            try {
                val value = block()
                activity.runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                activity.runOnUiThread { result.error("export_failed", error.message, null) }
            }
        }.start()
    }

    private companion object {
        const val PICK_EXPORT_LOCATION = 2041
    }
}
