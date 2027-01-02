package com.pl.shop.management

import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig
import java.io.File

/**
 * Kiri ASR small, through sherpa-onnx, with the settings that did best in khmer_voice_test.
 *
 * Kiri often misses the start of a short number. So it always hears [firstWord], a recording of
 * [FIRST], before the seller; that word is taken out of the text again.
 */
class Kiri(folder: File, private val firstWord: FloatArray) : Listener {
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

    private val voice = Loudness()

    /** The next piece of 16 kHz mono sound. Answers with all words so far; the last ones can still change. */
    override fun hear(sound: FloatArray, live: Boolean): String {
        val now = stream ?: recognizer.createStream("").also {
            it.acceptWaveform(firstWord, RATE)
            stream = it
            voice.reset()
        }
        now.acceptWaveform(voice.louder(sound), RATE)
        return words(now)
    }

    /** All words, now that nothing more is said. */
    override fun finish(): String {
        val now = stream ?: return ""
        // A second of quiet lets the last word out.
        now.acceptWaveform(FloatArray(RATE), RATE)
        now.inputFinished()
        return words(now).also { forget() }
    }

    /** Drops what was said so far. */
    override fun forget() {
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

    companion object {
        const val IS_HERE = true
        private const val RATE = 16_000
        private const val FIRST = "តម្លៃ"
    }
}
