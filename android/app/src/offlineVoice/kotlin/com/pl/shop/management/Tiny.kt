package com.pl.shop.management

import java.io.File
import java.io.IOException
import java.util.zip.GZIPInputStream

/**
 * Telegram's TinyASR, Khmer and English. The native part, and why it hears [firstWord] before the
 * seller, is in android/tinyasr.
 */
class Tiny(folder: File, temporary: File, firstWord: FloatArray) : Listener {
    private var native: Long

    init {
        if (!TinyLib.isHere) throw IOException("TinyASR does not run on this phone")
        // It reads unpacked files, and only while it loads.
        val model = File(temporary, "tiny.tzf")
        val vad = File(temporary, "tiny-vad.onnx")
        try {
            unpack(File(folder, "en-km.tzf.gz"), model)
            unpack(File(folder, "silero_vad.onnx.gz"), vad)
            native = TinyLib.open(model.path, vad.path, firstWord, THREADS)
        } finally {
            model.delete()
            vad.delete()
        }
        if (native == 0L) throw IOException("TinyASR did not load")
    }

    private var heard = false

    override fun hear(sound: FloatArray, live: Boolean): String {
        heard = true
        return text(TinyLib.hear(native, sound, live))
    }

    /** Customers and items of the shop, for the next round on. */
    fun names(names: List<String>) = TinyLib.names(native, (names.joinToString("\n") + "\u0000").toByteArray())

    override fun finish(): String {
        if (!heard) return ""
        heard = false
        return text(TinyLib.finish(native))
    }

    override fun forget() {
        heard = false
        TinyLib.forget(native)
    }

    override fun close() {
        if (native != 0L) TinyLib.close(native)
        native = 0L
    }

    private fun text(words: ByteArray?) = words?.toString(Charsets.UTF_8) ?: throw IOException("TinyASR could not write")

    private companion object {
        val THREADS = (Runtime.getRuntime().availableProcessors() / 2).coerceIn(1, 4)
    }

    private fun unpack(from: File, to: File) = GZIPInputStream(from.inputStream().buffered()).use { packed ->
        to.outputStream().use { packed.copyTo(it, 64 * 1024) }
    }
}

/** jni.c. */
internal object TinyLib {
    /** Built for arm64 only: false on a 32-bit phone or an emulator. */
    val isHere = runCatching { System.loadLibrary("tinyvoice") }.isSuccess

    @JvmStatic external fun open(model: String, vad: String, firstWord: FloatArray, threads: Int): Long
    @JvmStatic external fun hear(voice: Long, sound: FloatArray, live: Boolean): ByteArray?
    @JvmStatic external fun names(voice: Long, names: ByteArray)
    @JvmStatic external fun finish(voice: Long): ByteArray?
    @JvmStatic external fun forget(voice: Long)
    @JvmStatic external fun close(voice: Long)
}
