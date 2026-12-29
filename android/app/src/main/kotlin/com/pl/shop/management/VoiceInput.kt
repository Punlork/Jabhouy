package com.pl.shop.management

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.sqrt

/**
 * The assistant's microphone, two ways: Google's recognizer kept open through pauses, or a
 * plain recording for the seller's own computer, or for a model on the phone while it goes on. Unlike the speech_to_text plugin it picks
 * Google's engine by name, always sends the language, and listens again at once.
 */
class VoiceInput(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "jabhouy/voice")
    private val main = Handler(Looper.getMainLooper())
    private var afterPermission: ((Boolean) -> Unit)? = null
    private var listen: Listen? = null
    private var recording: Recording? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> withPermission { granted ->
                    close()
                    val id = call.argument<Int>("id") ?: 0
                    result.success(
                        granted && if (call.argument<Boolean>("record") == true) {
                            Recording(id, call.argument<Boolean>("live") == true).let { r -> r.start().also { ok -> if (ok) recording = r } }
                        } else {
                            Listen(id, call.argument<String>("locale") ?: "km-KH").let { l ->
                                l.start().also { ok -> if (ok) listen = l }
                            }
                        }
                    )
                }
                // The last words arrive before the answer; for a recording, the answer is the sound,
                // unless that was sent live: then its last piece arrives before the answer.
                "stop" -> {
                    val r = recording
                    val l = listen
                    recording = null
                    listen = null
                    when {
                        r != null -> r.stop { bytes -> result.success(bytes) }
                        l != null -> l.stop { result.success(null) }
                        else -> result.success(null)
                    }
                }
                "cancel" -> {
                    close()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        listen?.destroy()
        listen = null
        recording?.stop {}
        recording = null
    }

    private fun withPermission(then: (Boolean) -> Unit) {
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            then(true)
            return
        }
        afterPermission?.invoke(false)
        afterPermission = then
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION)
    }

    fun onPermission(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION) return
        val then = afterPermission
        afterPermission = null
        then?.invoke(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
    }

    private fun send(id: Int, event: String, value: Any? = null) {
        channel.invokeMethod(event, mapOf("id" to id, "value" to value))
    }

    /** One way to listen; the next is tried when this phone's engine refuses it. */
    private class Way(val engine: ComponentName?, val segmented: Boolean)

    private inner class Listen(private val id: Int, private val locale: String) : RecognitionListener {
        private val ways: List<Way>
        private var way = 0
        private var recognizer: SpeechRecognizer? = null
        private var stopped: (() -> Unit)? = null
        private var over = false
        private var heard = false
        private var startedAt = 0L
        private var quickEnds = 0

        init {
            val google = activity.packageManager
                .queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0)
                .mapNotNull { it.serviceInfo }
                .firstOrNull { it.packageName == GOOGLE }
                ?.let { ComponentName(it.packageName, it.name) }
            ways = buildList {
                // One listen that goes on through pauses: Android 13 and later.
                if (Build.VERSION.SDK_INT >= 33) add(Way(google, true))
                add(Way(google, false))
                if (google != null) add(Way(null, false))
            }
        }

        fun start(): Boolean {
            if (ways[0].engine == null && !SpeechRecognizer.isRecognitionAvailable(activity)) return false
            begin(fresh = true)
            return true
        }

        private fun begin(fresh: Boolean = false) {
            if (over) return
            val now = ways[way]
            if (fresh || recognizer == null) {
                recognizer?.destroy()
                recognizer = (if (now.engine == null) SpeechRecognizer.createSpeechRecognizer(activity)
                else SpeechRecognizer.createSpeechRecognizer(activity, now.engine))
                    .also { it.setRecognitionListener(this) }
            }
            startedAt = SystemClock.elapsedRealtime()
            recognizer?.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, locale)
                putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, PAUSE)
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, PAUSE)
                if (now.segmented && Build.VERSION.SDK_INT >= 33) {
                    putExtra(
                        RecognizerIntent.EXTRA_SEGMENTED_SESSION,
                        RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS,
                    )
                }
            })
        }

        /** Asks for the last words and waits a little for them. */
        fun stop(done: () -> Unit) {
            stopped = done
            recognizer?.stopListening()
            main.postDelayed({ finish() }, 2000)
        }

        private fun finish() {
            if (over) return
            val done = stopped
            destroy()
            done?.invoke()
        }

        fun destroy() {
            over = true
            recognizer?.destroy()
            recognizer = null
        }

        /** The engine ended by itself: listen again at once, unless it keeps ending. */
        private fun ended(delay: Long = 0) {
            if (over) return
            if (stopped != null) return finish()
            quickEnds = if (SystemClock.elapsedRealtime() - startedAt < 700) quickEnds + 1 else 0
            if (quickEnds > 5) return giveUp("stopped")
            main.postDelayed({ if (stopped == null) begin() }, delay)
        }

        private fun giveUp(event: String) {
            destroy()
            send(id, event)
        }

        private fun words(b: Bundle?, partial: Boolean = false) {
            val text = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()
            // Google sends the newest words, still likely to change, on the side.
            val loose = if (partial) b?.getStringArrayList("android.speech.extra.UNSTABLE_TEXT")?.firstOrNull().orEmpty() else ""
            val all = (text + loose).trim()
            if (over || all.isEmpty()) return
            heard = true
            send(id, "text", all)
        }

        override fun onPartialResults(partialResults: Bundle?) = words(partialResults, partial = true)

        override fun onSegmentResults(segmentResults: Bundle) {
            words(segmentResults)
            if (!over) send(id, "phrase")
        }

        override fun onEndOfSegmentedSession() = ended()

        override fun onResults(results: Bundle?) {
            words(results)
            if (!over) send(id, "phrase")
            ended()
        }

        override fun onError(error: Int) {
            if (over) return
            if (stopped != null) return finish()
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> ended()
                SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> ended(delay = 300)
                else -> when {
                    heard -> ended(delay = 300)
                    way < ways.lastIndex -> {
                        way++
                        main.post { if (stopped == null) begin(fresh = true) }
                    }
                    error == ERROR_LANGUAGE_NOT_SUPPORTED || error == ERROR_LANGUAGE_UNAVAILABLE ->
                        giveUp("languageMissing")
                    else -> giveUp("stopped")
                }
            }
        }

        // About -2 to 10.
        override fun onRmsChanged(rmsdB: Float) {
            if (!over) send(id, "level", ((rmsdB + 2.0) / 12).coerceIn(0.0, 1.0))
        }

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    /** 16 kHz mono, in memory only. [live] sends it on in pieces and keeps nothing. */
    private inner class Recording(private val id: Int, private val live: Boolean) {
        private var recorder: AudioRecord? = null
        @Volatile private var done: ((ByteArray) -> Unit)? = null

        @SuppressLint("MissingPermission")
        fun start(): Boolean {
            val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            if (min <= 0) return false
            val r = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE,
                AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, max(min, RATE),
            )
            if (r.state != AudioRecord.STATE_INITIALIZED) {
                r.release()
                return false
            }
            r.startRecording()
            if (r.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                r.release()
                return false
            }
            recorder = r
            thread(name = "voice-recording") { run(r) }
            return true
        }

        private fun run(r: AudioRecord) {
            val sound = ByteArrayOutputStream()
            val chunk = ShortArray(RATE / 20)
            while (done == null) {
                val n = r.read(chunk, 0, chunk.size)
                if (n < 0) break
                if (n == 0) continue
                var sum = 0.0
                val bytes = ByteBuffer.allocate(n * 2).order(ByteOrder.LITTLE_ENDIAN)
                for (i in 0 until n) {
                    bytes.putShort(chunk[i])
                    sum += chunk[i].toDouble() * chunk[i]
                }
                if (live || sound.size() < MAX_BYTES) sound.write(bytes.array())
                if (live && sound.size() >= PIECE_BYTES) sendOn(sound)
                val db = 20 * log10(max(sqrt(sum / n), 1.0) / 32768)
                main.post { if (done == null) send(id, "level", ((db + 55) / 40).coerceIn(0.0, 1.0)) }
            }
            r.stop()
            r.release()
            if (live) sendOn(sound)
            // The microphone was taken away: keep what there is until the seller taps stop.
            while (done == null) Thread.sleep(50)
            val result = wav(sound.toByteArray())
            main.post { done?.invoke(result) }
        }

        private fun sendOn(sound: ByteArrayOutputStream) {
            if (sound.size() == 0) return
            val piece = sound.toByteArray()
            sound.reset()
            main.post { send(id, "sound", piece) }
        }

        fun stop(then: (ByteArray) -> Unit) {
            done = then
        }

        private fun wav(pcm: ByteArray): ByteArray =
            ByteBuffer.allocate(44 + pcm.size).order(ByteOrder.LITTLE_ENDIAN)
                .put("RIFF".toByteArray()).putInt(36 + pcm.size).put("WAVEfmt ".toByteArray())
                .putInt(16).putShort(1).putShort(1).putInt(RATE).putInt(RATE * 2)
                .putShort(2).putShort(16)
                .put("data".toByteArray()).putInt(pcm.size).put(pcm).array()
    }

    private companion object {
        const val PERMISSION = 7301
        const val GOOGLE = "com.google.android.googlequicksearchbox"
        const val PAUSE = 10_000
        const val RATE = 16_000
        const val MAX_BYTES = 59 * RATE * 2

        /** A fifth of a second: words follow the voice closely. */
        const val PIECE_BYTES = RATE / 5 * 2

        // SpeechRecognizer's own names for these need Android 12.
        const val ERROR_LANGUAGE_NOT_SUPPORTED = 12
        const val ERROR_LANGUAGE_UNAVAILABLE = 13
    }
}
