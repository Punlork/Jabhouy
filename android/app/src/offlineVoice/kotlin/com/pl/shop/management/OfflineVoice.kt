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

/**
 * Speech to text without internet, to compare with Google: Kiri, a small model.
 * It is not in the app; it is downloaded once, when the seller asks for it.
 */
class OfflineVoice(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "jabhouy/offline_voice")
    private val main = Handler(Looper.getMainLooper())
    private val root = File(context.noBackupFilesDir, "voice")

    // One at a time, in order: a model is never closed while it is writing.
    private val writer = Executors.newSingleThreadExecutor()
    private val downloader = Executors.newSingleThreadExecutor()
    @Volatile private var download: ModelDownload? = null

    // Only touched on [writer].
    private var loaded: Kiri? = null

    init {
        // Krama, a second model until 29 Dec 2026, left 384 MB on the phones that had it.
        downloader.execute { runCatching { File(root, "krama").deleteRecursively() } }
        channel.setMethodCallHandler { call, result ->
            val model = VoiceModel.kiri
            if (call.argument<String>("model") != model.name) {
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
                    unload()
                    folder.deleteRecursively()
                }
                // Loading takes a moment, so it starts when the model is picked.
                "load" -> writer.run(result) {
                    load(model, folder)
                    true
                }
                // While the seller talks: a piece of sound in, all words so far out.
                "hear" -> {
                    val sound = call.argument<ByteArray>("sound") ?: ByteArray(0)
                    val first = call.argument<Boolean>("first") == true
                    writer.run(result) {
                        val kiri = load(model, folder)
                        if (first) kiri.forget()
                        kiri.hear(floats(sound))
                    }
                }
                "finish" -> writer.run(result) { loaded?.finish() ?: "" }
                "forget" -> writer.run(result) {
                    loaded?.forget()
                    null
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

    private fun load(model: VoiceModel, folder: File): Kiri {
        loaded?.let { return it }
        check(model.isIn(folder)) { "${model.name} is not on this phone" }
        val firstWord = context.assets.open("kiri/first-word.pcm").use { floats(it.readBytes()) }
        return Kiri(folder, firstWord).also { loaded = it }
    }

    private fun unload() {
        loaded?.close()
        loaded = null
    }

    fun close() {
        channel.setMethodCallHandler(null)
        download?.cancelled = true
        downloader.shutdown()
        writer.execute { unload() }
        writer.shutdown()
    }

    /** 16-bit samples, as VoiceInput sends them. */
    private fun floats(sound: ByteArray): FloatArray {
        val shorts = ByteBuffer.wrap(sound).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        return FloatArray(shorts.remaining()) { shorts.get(it) / 32768f }
    }
}
