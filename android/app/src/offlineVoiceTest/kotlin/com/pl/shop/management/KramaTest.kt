package com.pl.shop.management

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * The Kotlin port against the original krama_onnx.py, on the same sound. Runs only where
 * KRAMA_TEST names a folder with the model (krama/), the sound (clips/<id>.f32, 16 kHz)
 * and what the original wrote (krama-joint.json, from khmer_voice_test).
 */
class KramaTest {
    @Test
    fun writesWhatTheOriginalWrites() {
        val folder = System.getenv("KRAMA_TEST")?.let(::File)
        assumeTrue("KRAMA_TEST is not set", folder != null)
        val texts = JSONObject(File(folder, "krama-joint.json").readText()).getJSONObject("texts")
        val clips = File(folder, "clips").listFiles()!!.sorted()
        val written = Krama(File(folder, "krama"), threads = 1).use { krama ->
            val start = System.nanoTime()
            clips.associate { clip ->
                val floats = ByteBuffer.wrap(clip.readBytes()).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
                val sound = FloatArray(floats.remaining()).also { floats.get(it) }
                clip.nameWithoutExtension to krama.write(sound)
            }.also {
                println("Krama: ${clips.size} clips, ${(System.nanoTime() - start) / 1_000_000 / clips.size} ms each")
            }
        }
        assertEquals(texts.length(), clips.size)
        val different = written.filter { (id, text) -> text != texts.getString(id) }
        val list = different.map { (id, text) -> "$id: ${texts.getString(id)} / $text" }.joinToString("\n")
        println(list)
        // One may differ: on d-128 the original itself picks either of two spellings when the
        // sound changes by a millionth. (On Windows, Java 23's old msvcp140.dll crashes ONNX Runtime.)
        assertTrue(list, different.size <= 1)
    }
}
