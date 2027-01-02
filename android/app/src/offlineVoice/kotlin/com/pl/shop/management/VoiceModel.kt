package com.pl.shop.management

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** A speech model's files, at one fixed version on Hugging Face. */
class VoiceModel(val name: String, private val repo: String, private val commit: String, val files: List<Part>) {
    /** [path] is where the repo has it. */
    class Part(val name: String, val size: Long, val sha256: String, val path: String = name)

    val size = files.sumOf { it.size }

    fun url(part: Part) = URL("https://huggingface.co/$repo/resolve/$commit/${part.path}")

    /** A file gets its real name only once its checksum was right, so its size is enough here. */
    fun isIn(folder: File) = files.all { File(folder, it.name).length() == it.size }

    companion object {
        fun named(name: String?) = listOf(kiri, tiny).find { it.name == name }

        val kiri = VoiceModel(
            "kiri", "mrrtmob/kiri-asr-small", "a6fb7a177e07461ddd9541bfd9bd367b5e0d4d52",
            listOf(
                Part("encoder.int8.onnx", 26601373, "c7bd4948d99a2ea1a0266fd0436ccb41d110e9218655d86018a60cadde1716c4"),
                Part("decoder.int8.onnx", 540755, "4e6739a2d7694ae74d312dc344d5891ced4eb8e9aa89222a876292a0a1379ab4"),
                Part("joiner.int8.onnx", 259483, "096e60c7071f1695502598300453cc08a1f83bbea772bf5695ef19de769362f9"),
                Part("tokens.txt", 6972, "c262f1267620b7ce26783c230f51287aaaeb0607a477f9008bd0702b008aad39"),
            ),
        )

        /** Apache 2.0 since 29 Dec 2026. */
        val tiny = VoiceModel(
            "tiny", "TelegramMessenger/TinyASR", "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239",
            listOf(
                Part("en-km.tzf.gz", 30127841, "3c967ecf85208ef859f8610084df306b844f01a82f072aeda1413f960774d590", "models/en-km.tzf.gz"),
                Part("silero_vad.onnx.gz", 1936861, "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13", "models/silero_vad.onnx.gz"),
            ),
        )
    }
}

/** Downloads what is missing of [model] into [folder]; run again, it goes on where it stopped. */
class ModelDownload(
    private val model: VoiceModel,
    private val folder: File,
    private val onProgress: (Double) -> Unit,
) {
    @Volatile var cancelled = false
    private var told = -1L

    /** True when all is there, false when cancelled. Throws when the network or a file is bad. */
    fun run(): Boolean {
        if (!folder.isDirectory && !folder.mkdirs()) throw IOException("No folder $folder")
        var before = 0L
        for (part in model.files) {
            val file = File(folder, part.name)
            if (file.length() != part.size && !fetch(part, file, before)) return false
            before += part.size
        }
        return true
    }

    private fun fetch(part: VoiceModel.Part, file: File, before: Long): Boolean {
        val partial = File(folder, part.name + ".part")
        if (partial.length() > part.size) partial.delete()
        if (partial.length() < part.size && !receive(part, partial, before)) return false
        if (sha256(partial) != part.sha256) {
            partial.delete()
            throw IOException("${part.name} came through damaged")
        }
        if (!partial.renameTo(file)) throw IOException("Could not keep ${part.name}")
        return true
    }

    private fun receive(part: VoiceModel.Part, partial: File, before: Long): Boolean {
        val have = partial.length()
        val http = model.url(part).openConnection() as HttpURLConnection
        try {
            http.connectTimeout = 20_000
            http.readTimeout = 30_000
            // As stored, or the sizes would not match.
            http.setRequestProperty("Accept-Encoding", "identity")
            if (have > 0) http.setRequestProperty("Range", "bytes=$have-")
            val goesOn = http.responseCode == HttpURLConnection.HTTP_PARTIAL
            if (!goesOn && http.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("${part.name}: HTTP ${http.responseCode}")
            }
            var done = if (goesOn) have else 0L
            http.inputStream.use { from ->
                FileOutputStream(partial, goesOn).use { to ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelled) return false
                        val n = from.read(buffer)
                        if (n < 0) break
                        done += n
                        if (done > part.size) throw IOException("${part.name} is too long")
                        to.write(buffer, 0, n)
                        tell(before + done)
                    }
                }
            }
            if (done != part.size) throw IOException("${part.name} stopped at $done of ${part.size}")
            return true
        } finally {
            http.disconnect()
        }
    }

    /** Once per percent. */
    private fun tell(done: Long) {
        val percent = done * 100 / model.size
        if (percent == told) return
        told = percent
        onProgress(done.toDouble() / model.size)
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { from ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = from.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
