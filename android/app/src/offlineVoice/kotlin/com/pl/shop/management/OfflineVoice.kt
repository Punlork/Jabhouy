package com.pl.shop.management

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

/** Writes down 16 kHz mono sound, on this phone. */
interface Recognizer : AutoCloseable {
    fun write(sound: FloatArray): String
}

/**
 * Speech to text without internet, to compare with Google: Kiri (small) and Krama (large).
 * The models are not in the app; each is downloaded once, when the seller asks for it.
 */
class OfflineVoice(context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "jabhouy/offline_voice")
    private val main = Handler(Looper.getMainLooper())
    private val root = File(context.noBackupFilesDir, "voice")

    // One at a time, in order: a model is never closed while it is writing.
    private val writer = Executors.newSingleThreadExecutor()
    private val downloader = Executors.newSingleThreadExecutor()
    @Volatile private var download: ModelDownload? = null

    // Only touched on [writer].
    private var loaded: Pair<String, Recognizer>? = null

    init {
        channel.setMethodCallHandler { call, result ->
            val model = VoiceModel.all[call.argument<String>("model")]
            if (model == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val folder = File(root, model.name)
            when (call.method) {
                "ready" -> result.success(model.isIn(folder))
                "download" -> {
                    if (download != null) {
                        result.error("busy", null, null)
                        return@setMethodCallHandler
                    }
                    val now = ModelDownload(model, folder) { done ->
                        main.post {
                            channel.invokeMethod("progress", mapOf("model" to model.name, "value" to done))
                        }
                    }
                    download = now
                    downloader.run(result, before = { download = null }) { now.run() }
                }
                "cancelDownload" -> {
                    download?.cancelled = true
                    result.success(null)
                }
                "remove" -> writer.run(result) {
                    if (loaded?.first == model.name) unload()
                    folder.deleteRecursively()
                }
                // Loading takes a moment, so it starts when the model is picked.
                "load" -> writer.run(result) {
                    load(model, folder)
                    true
                }
                "write" -> {
                    val wav = call.argument<ByteArray>("wav") ?: ByteArray(0)
                    writer.run(result) { load(model, folder).write(floats(wav)) }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Runs [work] here and answers on the main thread; [before] runs there just before the answer. */
    private fun java.util.concurrent.ExecutorService.run(
        result: MethodChannel.Result,
        before: () -> Unit = {},
        work: () -> Any?,
    ) = execute {
        // Throwable: a missing native library or too little memory is an Error.
        val answer = runCatching(work)
        main.post {
            before()
            answer.fold(result::success) {
                Log.w("OfflineVoice", it)
                result.error("failed", it.toString(), null)
            }
        }
    }

    private fun load(model: VoiceModel, folder: File): Recognizer {
        loaded?.let { (name, recognizer) -> if (name == model.name) return recognizer }
        // Krama needs a lot of memory: never two at once.
        unload()
        check(model.isIn(folder)) { "${model.name} is not on this phone" }
        return when (model) {
            VoiceModel.kiri -> Kiri(folder)
            else -> Krama(folder)
        }.also { loaded = model.name to it }
    }

    private fun unload() {
        loaded?.second?.close()
        loaded = null
    }

    fun close() {
        channel.setMethodCallHandler(null)
        download?.cancelled = true
        downloader.shutdown()
        writer.execute { unload() }
        writer.shutdown()
    }

    /** The samples of VoiceInput's WAV: 16-bit, after a 44-byte header. */
    private fun floats(wav: ByteArray): FloatArray {
        if (wav.size <= 44) return FloatArray(0)
        val shorts = ByteBuffer.wrap(wav, 44, wav.size - 44).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        return FloatArray(shorts.remaining()) { shorts.get(it) / 32768f }
    }
}
