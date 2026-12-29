package com.pl.shop.management

import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineStream
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig
import java.io.File

/** Kiri ASR small, through sherpa-onnx, with the settings that did best in khmer_voice_test. */
class Kiri(folder: File) : AutoCloseable {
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
        ),
    )

    /** What is being said now. */
    private var stream: OnlineStream? = null

    /** The next piece of 16 kHz mono sound. Answers with all words so far; the last ones can still change. */
    fun hear(sound: FloatArray): String {
        val now = stream ?: recognizer.createStream("").also { stream = it }
        now.acceptWaveform(sound, RATE)
        return words(now)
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
        return recognizer.getResult(now).text.trim()
    }

    override fun close() {
        forget()
        recognizer.release()
    }

    private companion object {
        const val RATE = 16_000
    }
}
