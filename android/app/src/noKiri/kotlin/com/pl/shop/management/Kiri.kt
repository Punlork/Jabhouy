package com.pl.shop.management

import java.io.File
import java.io.IOException

/** Stand-in for builds with only TinyASR: Kiri's native library is large. */
@Suppress("UNUSED_PARAMETER")
class Kiri(folder: File, firstWord: FloatArray) : Listener {
    init {
        throw IOException("Kiri is not in this build")
    }

    override fun hear(sound: FloatArray, live: Boolean) = ""
    override fun finish() = ""
    override fun forget() {}
    override fun close() {}

    companion object {
        const val IS_HERE = false
    }
}
