package com.dhhieu113pro.vie_app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.min
import kotlin.math.roundToInt

internal fun renderPdfThumbnail(path: String): ByteArray? {
    val file = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
    val renderer = try {
        PdfRenderer(file)
    } catch (error: Exception) {
        file.close()
        throw error
    }
    return renderer.use {
        if (it.pageCount == 0) return null
        it.openPage(0).use { page ->
            val scale = min(144.0 / page.width, 192.0 / page.height)
            val width = (page.width * scale).roundToInt().coerceAtLeast(1)
            val height = (page.height * scale).roundToInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            try {
                bitmap.eraseColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                ByteArrayOutputStream().use { output ->
                    if (bitmap.compress(Bitmap.CompressFormat.JPEG, 85, output)) output.toByteArray() else null
                }
            } finally {
                bitmap.recycle()
            }
        }
    }
}
