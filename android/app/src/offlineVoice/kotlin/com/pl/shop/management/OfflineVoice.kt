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
 * Speech to text without internet: TinyASR for every mic, and Kiri to compare in builds that have it.
 * They are not in the app; each is downloaded once, when the seller asks for it. One is loaded at a time.
 */
class OfflineVoice(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "jabhouy/offline_voice")
    private val main = Handler(Looper.getMainLooper())
    private val root = File(context.noBackupFilesDir, "voice")

    // One at a time, in order: a model is never closed while it is writing.
    private val writer = Executors.newSingleThreadExecutor()
    private val downloader = Executors.newSingleThreadExecutor()
    @Volatile private var download: ModelDownload? = null

    /** The seller has stopped talking. */
    @Volatile private var stopped = false

    // Only touched on [writer].
    private var loaded: Listener? = null
    private var loadedName: String? = null

    init {
        // Krama, a second model until 29 Dec 2026, left 384 MB on the phones that had it.
        downloader.execute { runCatching { File(root, "krama").deleteRecursively() } }
        channel.setMethodCallHandler { call, result ->
            val model = VoiceModel.named(call.argument<String>("model"))
            if (model == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val folder = File(root, model.name)
            when (call.method) {
                "runs" -> result.success(if (model == VoiceModel.tiny) TinyLib.isHere else Kiri.IS_HERE)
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
                    if (loadedName == model.name) unload()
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
                    val names = call.argument<List<String>>("names")
                    if (first) stopped = false
                    writer.run(result) {
                        val listener = load(model, folder)
                        if (first) {
                            listener.forget()
                            if (names != null && listener is Tiny) listener.names(names)
                        }
                        listener.hear(floats(sound), live = !stopped)
                    }
                }
                "finish" -> {
                    // Pieces still waiting need no words of their own.
                    stopped = true
                    writer.run(result) { loaded?.takeIf { loadedName == model.name }?.finish() ?: "" }
                }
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

    private fun load(model: VoiceModel, folder: File): Listener {
        loaded?.takeIf { loadedName == model.name }?.let { return it }
        check(model.isIn(folder)) { "${model.name} is not on this phone" }
        val firstWord = context.assets.open("kiri/first-word.pcm").use { floats(it.readBytes()) }
        unload()
        val listener = when (model) {
            VoiceModel.kiri -> Kiri(folder, firstWord)
            else -> Tiny(folder, context.cacheDir, firstWord)
        }
        loaded = listener
        loadedName = model.name
        return listener
    }

    private fun unload() {
        loaded?.close()
        loaded = null
        loadedName = null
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
