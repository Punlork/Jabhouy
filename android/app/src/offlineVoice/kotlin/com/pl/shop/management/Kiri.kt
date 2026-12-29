package com.pl.shop.management

import com.k2fsa.sherpa.onnx.OnlineModelConfig
import com.k2fsa.sherpa.onnx.OnlineRecognizer
import com.k2fsa.sherpa.onnx.OnlineRecognizerConfig
import com.k2fsa.sherpa.onnx.OnlineTransducerModelConfig
import java.io.File

/** Kiri ASR small, through sherpa-onnx, with the settings that did best in khmer_voice_test. */
class Kiri(folder: File) : Recognizer {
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
            ),
            enableEndpoint = false,
            decodingMethod = "modified_beam_search",
        ),
    )

    override fun write(sound: FloatArray): String {
        val stream = recognizer.createStream("")
        try {
            // A second of quiet lets the last word out.
            val all = sound.copyOf(sound.size + RATE)
            // A tenth of a second at a time, like a live microphone.
            for (at in all.indices step RATE / 10) {
                stream.acceptWaveform(all.copyOfRange(at, minOf(at + RATE / 10, all.size)), RATE)
                while (recognizer.isReady(stream)) recognizer.decode(stream)
            }
            stream.inputFinished()
            while (recognizer.isReady(stream)) recognizer.decode(stream)
            return recognizer.getResult(stream).text.trim()
        } finally {
            stream.release()
        }
    }

    override fun close() = recognizer.release()

    private companion object {
        const val RATE = 16_000
    }
}
