package com.dhhieu113pro.vieneu_app

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.SonicAudioProcessor
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt

private data class Pcm(val channels: Int, val sampleRate: Int, val encoding: Int, val bits: Int)
private data class Wave(val pcm: Pcm, val offset: Long, val length: Long)

private fun RandomAccessFile.readWave(): Wave {
    require(readInt() == 0x52494646) { "Expected a RIFF WAV file" }
    skipBytes(4)
    require(readInt() == 0x57415645) { "Expected a WAV file" }
    var pcm: Pcm? = null
    while (filePointer + 8 <= length()) {
        val chunk = readInt()
        val size = Integer.toUnsignedLong(Integer.reverseBytes(readInt()))
        val start = filePointer
        require(size <= length() - start) { "Truncated WAV chunk" }
        when (chunk) {
            0x666d7420 -> {
                require(size >= 16) { "Invalid WAV format" }
                val bytes = ByteArray(minOf(size, 40).toInt())
                readFully(bytes)
                val info = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
                var encoding = info.getShort(0).toInt() and 0xffff
                if (encoding == 0xfffe && bytes.size >= 40) {
                    encoding = info.getShort(24).toInt() and 0xffff
                }
                pcm = Pcm(
                    info.getShort(2).toInt(), info.getInt(4),
                    encoding, info.getShort(14).toInt(),
                )
            }
            0x64617461 -> return Wave(checkNotNull(pcm), start, size)
        }
        seek(start + size + size % 2)
    }
    error("WAV audio data is missing")
}

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
internal fun renderWav(
    file: File,
    paragraphs: List<List<String>>,
    rate: Float,
    pauseSeconds: Int,
) {
    require(paragraphs.isNotEmpty() && paragraphs.all { it.isNotEmpty() })
    require(rate.isFinite() && rate > 0 && pauseSeconds >= 0)
    val format = RandomAccessFile(paragraphs.first().first(), "r").use { it.readWave().pcm }
    require(format.sampleRate > 0 && format.channels in 1..2)
    val frameSize = format.channels * 2
    val silence = ByteArray(8192)
    val inputBytes = ByteArray(8192)
    val pcmBuffer = ByteBuffer.allocateDirect(16384).order(ByteOrder.LITTLE_ENDIAN)
    val outputBytes = ByteArray(8192)

    RandomAccessFile(file, "rw").use { output ->
        output.setLength(44)
        output.seek(44)
        fun write(buffer: ByteBuffer) {
            while (buffer.hasRemaining()) {
                val count = minOf(buffer.remaining(), outputBytes.size)
                buffer.get(outputBytes, 0, count)
                output.write(outputBytes, 0, count)
            }
        }
        for ((index, sections) in paragraphs.withIndex()) {
            if (index > 0) {
                var remaining = pauseSeconds.toLong() * format.sampleRate * frameSize
                while (remaining > 0) {
                    val count = minOf(remaining, silence.size.toLong()).toInt()
                    output.write(silence, 0, count)
                    remaining -= count
                }
            }
            val processor = SonicAudioProcessor().apply {
                setSpeed(rate)
                configure(AudioProcessor.AudioFormat(
                    format.sampleRate, format.channels, C.ENCODING_PCM_16BIT,
                ))
                flush()
            }
            for (path in sections) {
                RandomAccessFile(path, "r").use { input ->
                    val (pcm, offset, length) = input.readWave()
                    require(pcm.sampleRate == format.sampleRate && pcm.channels == format.channels) {
                        "Audio sections use different sample rates or channel counts"
                    }
                    val sampleSize = pcm.bits / 8
                    val inputFrameSize = sampleSize * pcm.channels
                    require((pcm.encoding == 1 && pcm.bits in listOf(16, 24, 32)) ||
                        (pcm.encoding == 3 && pcm.bits == 32)) { "Unsupported WAV encoding" }
                    require(length % inputFrameSize == 0L) { "Truncated PCM frame" }
                    val chunkSize = inputBytes.size / inputFrameSize * inputFrameSize
                    input.seek(offset)
                    var remaining = length
                    val source = ByteBuffer.wrap(inputBytes).order(ByteOrder.LITTLE_ENDIAN)
                    while (remaining > 0) {
                        val count = minOf(remaining, chunkSize.toLong()).toInt()
                        input.readFully(inputBytes, 0, count)
                        source.clear()
                        source.limit(count)
                        pcmBuffer.clear()
                        while (source.hasRemaining()) {
                            val sample = when {
                                pcm.encoding == 3 -> {
                                    val value = source.float
                                    if (value.isFinite()) {
                                        (value.coerceIn(-1f, 1f) * 32767).roundToInt()
                                    } else 0
                                }
                                pcm.bits == 16 -> source.short.toInt()
                                pcm.bits == 24 -> {
                                    source.get()
                                    val low = source.get().toInt() and 0xff
                                    (source.get().toInt() shl 8) or low
                                }
                                else -> source.int shr 16
                            }
                            pcmBuffer.putShort(sample.toShort())
                        }
                        pcmBuffer.flip()
                        if (processor.isActive) {
                            processor.queueInput(pcmBuffer)
                            write(processor.output)
                        } else {
                            write(pcmBuffer)
                        }
                        remaining -= count
                    }
                }
            }
            if (processor.isActive) {
                processor.queueEndOfStream()
                write(processor.output)
                check(processor.isEnded)
            }
        }
        val size = output.length() - 44
        require(size <= 0xffffffffL - 36) { "Export exceeds the WAV file size limit" }
        val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray()).putInt((36 + size).toInt())
            .put("WAVEfmt ".toByteArray()).putInt(16)
            .putShort(1).putShort(format.channels.toShort()).putInt(format.sampleRate)
            .putInt(format.sampleRate * frameSize).putShort(frameSize.toShort()).putShort(16)
            .put("data".toByteArray()).putInt(size.toInt())
        output.seek(0)
        output.write(header.array())
    }
}
