package com.pl.shop.management

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger

/** Stand-in for builds with FEATURE_TINY_MIC and FEATURE_OFFLINE_VOICE off. */
@Suppress("UNUSED_PARAMETER")
class OfflineVoice(context: Context, messenger: BinaryMessenger) {
    fun close() {}
}
