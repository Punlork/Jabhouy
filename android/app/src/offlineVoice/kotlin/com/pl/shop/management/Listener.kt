package com.pl.shop.management

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** A speech model that is loaded and writes while the seller talks. */
interface Listener : AutoCloseable {
    /**
     * The next piece of 16 kHz mono sound. Answers with all words so far; the last ones can still change.
     * Not [live]: the seller has stopped and [finish] comes next, so words are not needed before that.
     */
    fun hear(sound: FloatArray, live: Boolean): String

    /** All words, now that nothing more is said. */
    fun finish(): String

    /** Drops what was said so far. */
    fun forget()
}

/** Kiri hears a quiet voice badly, so that is turned up, by its loudest moment so far. TinyASR does it by itself. */
class Loudness {
    private var loudest = QUIET
    private var gain = 0f

    fun reset() {
        loudest = QUIET
        gain = 0f
    }

    fun louder(sound: FloatArray): FloatArray {
        for (it in sound) loudest = max(loudest, abs(it))
        val next = max(1f, LOUD / loudest)
        val before = if (gain == 0f) next else gain
        gain = next
        // Over 10 ms, or it would click.
        return FloatArray(sound.size) {
            val now = before + (next - before) * min(it / 160f, 1f)
            (sound[it] * now).coerceIn(-1f, 1f)
        }
    }

    private companion object {
        const val LOUD = 0.25f

        /** Quieter than this is taken for the room. */
        const val QUIET = 0.03f
    }
}
