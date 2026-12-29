package com.pl.shop.management

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.LongBuffer
import java.util.zip.ZipFile
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.ln1p
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Krama ASR v3, a port of the "joint" mode of its own krama_onnx.py (Apache-2.0): the encoder
 * hears the sounds, and a beam search weighs them (CTC) against a decoder that knows what
 * Khmer looks like. KramaTest compares it with the original.
 */
class Krama(folder: File, threads: Int = 4) : Recognizer {
    private val env = OrtEnvironment.getEnvironment().apply { setTelemetry(false) }
    private val encoder: OrtSession
    private val decoder: OrtSession
    private val window: FloatArray
    private val melFilters: FloatArray
    private val tokens: List<String>

    init {
        ZipFile(File(folder, "logmel_params.npz")).use { zip ->
            window = npy(zip, "window.npy", FRAME)
            melFilters = npy(zip, "mel_filters.npy", BINS * MELS)
        }
        val list = JSONObject(File(folder, "vocab.json").readText()).getJSONArray("tokens")
        tokens = List(list.length()) { list.getString(it) }
        OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(threads)
            encoder = env.createSession(File(folder, "encoder.int8.onnx").path, options)
            decoder = try {
                env.createSession(File(folder, "decoder.int8.onnx").path, options)
            } catch (e: Throwable) {
                encoder.close()
                throw e
            }
        }
    }

    override fun close() {
        encoder.close()
        decoder.close()
    }

    override fun write(sound: FloatArray): String =
        split(sound).joinToString("") { part ->
            hear(part).joinToString("") { if (it in SPECIAL) "" else tokens[it] }
        }.trim()

    /** One part's token ids. */
    private fun hear(sound: FloatArray): List<Int> {
        val frames = (sound.size + FRAME / 2 - (FRAME + 1)).let { if (it < 0) 0 else it / HOP + 1 }
        if (frames == 0) return emptyList()
        val (features, mask) = logMel(sound, frames)
        val shape = longArrayOf(1, frames.toLong(), MELS.toLong())
        OnnxTensor.createTensor(env, floats(features), shape).use { f ->
            OnnxTensor.createTensor(env, arrayOf(mask)).use { m ->
                encoder.run(mapOf("input_features" to f, "feature_mask" to m)).use { out ->
                    @Suppress("UNCHECKED_CAST")
                    val length = (out.get("encoder_mask").get().value as Array<BooleanArray>)[0].count { it }
                    if (length == 0) return emptyList()
                    val logits = (out.get("logits").get() as OnnxTensor).floatBuffer
                    val ctc = Array(length) { t ->
                        FloatArray(VOCAB).also {
                            logits.position(t * VOCAB)
                            logits.get(it)
                            logSoftmax(it)
                        }
                    }
                    val hidden = FloatArray(length * WIDTH)
                    (out.get("encoder_hidden").get() as OnnxTensor).floatBuffer.get(hidden)
                    return search(ctc, hidden)
                }
            }
        }
    }

    private fun logMel(sound: FloatArray, frames: Int): Pair<FloatArray, BooleanArray> {
        val pad = FRAME / 2
        val out = FloatArray(frames * MELS)
        val mask = BooleanArray(frames)
        val re = DoubleArray(FFT)
        val im = DoubleArray(FFT)
        val mels = DoubleArray(MELS)
        for (t in 0 until frames) {
            // A frame that touches the end stays all zeros.
            mask[t] = t * HOP + FRAME < sound.size + pad
            if (!mask[t]) continue
            re.fill(0.0)
            im.fill(0.0)
            for (i in 0 until FRAME) {
                val at = t * HOP + i - pad
                if (at >= 0) re[i] = (sound[at] * window[i]).toDouble()
            }
            fft(re, im)
            mels.fill(0.0)
            for (bin in 0 until BINS) {
                val size = sqrt(re[bin] * re[bin] + im[bin] * im[bin])
                for (m in 0 until MELS) mels[m] += size * melFilters[bin * MELS + m]
            }
            for (m in 0 until MELS) out[t * MELS + m] = ln(mels[m] + MEL_FLOOR).toFloat()
        }
        return out to mask
    }

    /** A sentence still being written. [rn] and [rb]: its CTC score up to each moment, ending in its last token or in a blank. */
    private class Beam(val ids: IntArray, val decoderScore: Double, val rn: FloatArray, val rb: FloatArray)

    private class Next(val beam: Beam, val token: Int, val score: Double, val decoderScore: Double)

    private class Done(val ids: IntArray, val score: Double)

    /** Joint CTC and decoder beam search (Watanabe 2017). */
    private fun search(ctc: Array<FloatArray>, hidden: FloatArray): List<Int> {
        val length = ctc.size
        val blanks = FloatArray(length)
        var sum = 0f
        for (t in 0 until length) {
            sum += ctc[t][BLANK]
            blanks[t] = sum
        }
        var beams = listOf(Beam(intArrayOf(EDGE), 0.0, FloatArray(length) { NEVER }, blanks))
        val done = mutableListOf<Done>()
        Memory(hidden, length).use { memory ->
            for (step in 0 until min(MAX_TOKENS, length)) {
                val next = mutableListOf<Next>()
                val scores = memory.next(beams)
                beams.forEachIndexed { b, beam ->
                    val row = scores[b]
                    val stop = CTC_WEIGHT * logAdd(beam.rn[length - 1], beam.rb[length - 1]) +
                        DECODER_WEIGHT * (beam.decoderScore + row[EDGE])
                    done += Done(beam.ids, stop)
                    for (token in best(row, CANDIDATES)) {
                        if (token == EDGE) continue
                        val heard = ctcScore(ctc, beam, token, step)
                        if (heard <= NEVER / 1e10) continue
                        val score = beam.decoderScore + row[token]
                        next += Next(beam, token, CTC_WEIGHT * heard + DECODER_WEIGHT * score, score)
                    }
                }
                if (next.isEmpty()) break
                next.sortByDescending { it.score }
                if (done.size >= BEAMS) {
                    done.sortByDescending { it.score }
                    if (next[0].score < done[BEAMS - 1].score) break
                }
                beams = next.take(BEAMS).map { advance(ctc, it, step) }
            }
        }
        // Nothing here ends at the length limit without having been offered to [done].
        return done.maxBy { it.score }.ids.drop(1)
    }

    /** How well the sound fits [beam] followed by [token] and anything after. */
    private fun ctcScore(ctc: Array<FloatArray>, beam: Beam, token: Int, step: Int): Double {
        val length = ctc.size
        val same = step > 0 && beam.ids.last() == token
        val terms = DoubleArray(length - step) { i ->
            val t = step + i
            val before = when {
                step == 0 -> if (t == 0) 0.0 else beam.rb[t - 1].toDouble()
                // The same token twice needs a blank between.
                same -> beam.rb[t - 1].toDouble()
                else -> logAdd(beam.rb[t - 1], beam.rn[t - 1])
            }
            before + ctc[t][token]
        }
        val top = terms.max()
        if (top <= NEVER * 0.5) return NEVER.toDouble()
        return top + ln(terms.sumOf { exp(it - top) })
    }

    private fun advance(ctc: Array<FloatArray>, next: Next, step: Int): Beam {
        val length = ctc.size
        val old = next.beam
        val same = step > 0 && old.ids.last() == next.token
        val rn = FloatArray(length) { NEVER }
        val rb = FloatArray(length) { NEVER }
        if (step == 0) rn[0] = ctc[0][next.token]
        for (t in max(1, step) until length) {
            val before = if (step == 0 || same) old.rb[t - 1].toDouble() else logAdd(old.rb[t - 1], old.rn[t - 1])
            rn[t] = (logAdd(rn[t - 1].toDouble(), before) + ctc[t][next.token]).toFloat()
            rb[t] = (logAdd(rb[t - 1], rn[t - 1]) + ctc[t][BLANK]).toFloat()
        }
        return Beam(old.ids + next.token, next.decoderScore, rn, rb)
    }

    /** The decoder with what the encoder heard, copied once per beam as the model wants it. */
    private inner class Memory(private val hidden: FloatArray, private val length: Int) : AutoCloseable {
        private var count = 0
        private var heard: OnnxTensor? = null
        private var mask: OnnxTensor? = null

        /** For each beam, how likely each token comes next. */
        fun next(beams: List<Beam>): List<FloatArray> {
            if (beams.size != count) {
                close()
                count = beams.size
                val copies = direct(4L * count * hidden.size).asFloatBuffer()
                repeat(count) { copies.put(hidden) }
                copies.rewind()
                heard = OnnxTensor.createTensor(env, copies, longArrayOf(count.toLong(), length.toLong(), WIDTH.toLong()))
                mask = OnnxTensor.createTensor(env, Array(count) { BooleanArray(length) { true } })
            }
            val size = beams[0].ids.size
            val ids = direct(8L * count * size).asLongBuffer()
            for (beam in beams) for (id in beam.ids) ids.put(id.toLong())
            ids.rewind()
            return OnnxTensor.createTensor(env, ids as LongBuffer, longArrayOf(count.toLong(), size.toLong())).use { input ->
                decoder.run(mapOf("input_ids" to input, "encoder_hidden" to heard, "encoder_mask" to mask)).use { out ->
                    val logits = (out.get("logits").get() as OnnxTensor).floatBuffer
                    List(count) { b ->
                        FloatArray(VOCAB).also {
                            logits.position((b * size + size - 1) * VOCAB)
                            logits.get(it)
                            for (id in NEVER_WRITTEN) it[id] = Float.NEGATIVE_INFINITY
                            logSoftmax(it)
                        }
                    }
                }
            }
        }

        override fun close() {
            heard?.close()
            mask?.close()
            heard = null
            mask = null
        }
    }

    companion object {
        private const val RATE = 16_000
        private const val FRAME = 320
        private const val HOP = 160
        private const val FFT = 512
        private const val BINS = FFT / 2 + 1
        private const val MELS = 128
        private const val MEL_FLOOR = 0.001
        private const val VOCAB = 4096
        private const val WIDTH = 512

        private const val BLANK = 0
        /** Starts and ends a sentence. */
        private const val EDGE = 1
        private const val UNKNOWN = 2
        private const val PADDING = 4095
        private val SPECIAL = setOf(BLANK, EDGE, UNKNOWN, PADDING)
        private val NEVER_WRITTEN = intArrayOf(BLANK, UNKNOWN, PADDING)

        private const val BEAMS = 8
        private const val CANDIDATES = 32
        private const val MAX_TOKENS = 256
        private const val CTC_WEIGHT = 0.25
        private const val DECODER_WEIGHT = 0.75

        /** Log of "cannot be". */
        private const val NEVER = -1e30f

        private fun direct(bytes: Long): ByteBuffer =
            ByteBuffer.allocateDirect(Math.toIntExact(bytes)).order(ByteOrder.nativeOrder())

        private fun floats(values: FloatArray): FloatBuffer =
            direct(4L * values.size).asFloatBuffer().apply {
                put(values)
                rewind()
            }

        private fun logAdd(a: Float, b: Float) = logAdd(a.toDouble(), b.toDouble())

        private fun logAdd(a: Double, b: Double) = max(a, b) + ln1p(exp(-abs(a - b)))

        private fun logSoftmax(x: FloatArray) {
            val top = x.max()
            var sum = 0.0
            for (v in x) sum += exp((v - top).toDouble())
            val less = top + ln(sum).toFloat()
            for (i in x.indices) x[i] -= less
        }

        /** The places of the [count] largest values, largest first. */
        private fun best(row: FloatArray, count: Int): IntArray {
            val top = IntArray(count)
            var size = 0
            for (i in row.indices) {
                if (size == count && row[i] <= row[top[size - 1]]) continue
                var at = if (size < count) size++ else size - 1
                while (at > 0 && row[top[at - 1]] < row[i]) {
                    top[at] = top[at - 1]
                    at--
                }
                top[at] = i
            }
            return top
        }

        /** In place; the length is a power of two. */
        private fun fft(re: DoubleArray, im: DoubleArray) {
            val n = re.size
            var j = 0
            for (i in 1 until n) {
                var bit = n shr 1
                while (j and bit != 0) {
                    j = j xor bit
                    bit = bit shr 1
                }
                j = j xor bit
                if (i < j) {
                    re[i] = re[j].also { re[j] = re[i] }
                    im[i] = im[j].also { im[j] = im[i] }
                }
            }
            var size = 2
            while (size <= n) {
                val half = size / 2
                for (k in 0 until half) {
                    val wr = cos(-2 * PI * k / size)
                    val wi = sin(-2 * PI * k / size)
                    for (a in k until n step size) {
                        val b = a + half
                        val r = re[b] * wr - im[b] * wi
                        val i = re[b] * wi + im[b] * wr
                        re[b] = re[a] - r
                        im[b] = im[a] - i
                        re[a] += r
                        im[a] += i
                    }
                }
                size *= 2
            }
        }

        /** Krama takes 25 seconds at a time: longer sound is cut where it is quietest. */
        private fun split(sound: FloatArray): List<FloatArray> {
            val most = 25 * RATE
            val quiet = RATE / 10
            val parts = mutableListOf<FloatArray>()
            var start = 0
            while (sound.size - start > most) {
                var cut = 0
                var least = Double.MAX_VALUE
                for (at in start + (most * 0.72).toInt()..start + most - quiet step quiet / 2) {
                    var energy = 0.0
                    for (i in at until at + quiet) energy += sound[i].toDouble() * sound[i]
                    if (energy < least) {
                        least = energy
                        cut = at + quiet / 2
                    }
                }
                parts += sound.copyOfRange(start, cut)
                start = cut
            }
            parts += sound.copyOfRange(start, sound.size)
            return parts
        }

        /** Numpy's file format: little-endian floats after a text header. */
        private fun npy(zip: ZipFile, name: String, size: Int): FloatArray {
            val bytes = ByteBuffer.wrap(zip.getInputStream(zip.getEntry(name)).use { it.readBytes() })
                .order(ByteOrder.LITTLE_ENDIAN)
            val header = String(bytes.array(), 0, bytes.array().size - size * 4, Charsets.ISO_8859_1)
            check("'<f4'" in header && "'fortran_order': False" in header) { "$name: unexpected format" }
            bytes.position(bytes.array().size - size * 4)
            return FloatArray(size).also { bytes.asFloatBuffer().get(it) }
        }
    }
}
