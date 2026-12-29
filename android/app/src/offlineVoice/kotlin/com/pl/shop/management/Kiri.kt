package com.pl.shop.management

import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig
import java.io.File
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Kiri ASR small, through sherpa-onnx, with the settings that did best in khmer_voice_test.
 *
 * Kiri often misses the start of a short number. So it always hears [firstWord], a recording of
 * [FIRST], before the seller; that word is taken out of the text again.
 */
class Kiri(folder: File, private val firstWord: FloatArray) : AutoCloseable {
    private val recognizer = OnlineRecognizer(
        null,
        OnlineRecognizerConfig(
            modelConfig = OnlineModelConfig(
                transducer = OnlineTransducerModelConfig(
                    encoder = File(folder, "encoder.int8.onnx").path,
                    decoder = File(folder, "decoder.int8.onnx").path,
                    joiner = File(folder, "joiner.int8.onnx").path,
                ),
                tokens = File(folder, "tokens.txt").path,
                numThreads = 2,
                modelingUnit = "bpe",
                bpeVocab = KiriHints.writeParts(folder).path,
            ),
            enableEndpoint = false,
            decodingMethod = "modified_beam_search",
            maxActivePaths = KiriHints.PATHS,
            hotwordsFile = KiriHints.writeWords(folder).path,
            hotwordsScore = KiriHints.SCORE,
            // Skips fewer sounds; its makers advise 1 to 2.
            blankPenalty = 1.5f,
        ),
    )

    /** What is being said now. */
    private var stream: OnlineStream? = null

    /** The next piece of 16 kHz mono sound. Answers with all words so far; the last ones can still change. */
    fun hear(sound: FloatArray): String {
        val now = stream ?: recognizer.createStream("").also {
            it.acceptWaveform(firstWord, RATE)
            stream = it
            loudest = QUIET
            gain = 0f
        }
        now.acceptWaveform(louder(sound), RATE)
        return words(now)
    }

    private var loudest = QUIET
    private var gain = 0f

    /** Kiri hears a quiet voice badly, so that is turned up, by its loudest moment so far. */
    private fun louder(sound: FloatArray): FloatArray {
        for (it in sound) loudest = max(loudest, abs(it))
        val next = max(1f, LOUD / loudest)
        val before = if (gain == 0f) next else gain
        gain = next
        // Over 10 ms, or it would click.
        return FloatArray(sound.size) {
            val now = before + (next - before) * min(it / (RATE / 100f), 1f)
            (sound[it] * now).coerceIn(-1f, 1f)
        }
    }

    /** All words, now that nothing more is said. */
    fun finish(): String {
        val now = stream ?: return ""
        // A second of quiet lets the last word out.
        now.acceptWaveform(FloatArray(RATE), RATE)
        now.inputFinished()
        return words(now).also { forget() }
    }

    /** Drops what was said so far. */
    fun forget() {
        stream?.release()
        stream = null
    }

    private fun words(now: OnlineStream): String {
        while (recognizer.isReady(now)) recognizer.decode(now)
        val text = recognizer.getResult(now).text.trim()
        // Not all of it written yet: nothing of the seller either.
        return if (FIRST.startsWith(text)) "" else text.removePrefix(FIRST).trim()
    }

    override fun close() {
        forget()
        recognizer.release()
    }

    private companion object {
        const val RATE = 16_000
        const val FIRST = "តម្លៃ"
        const val LOUD = 0.25f

        /** Quieter than this is taken for the room. */
        const val QUIET = 0.03f
    }
}
