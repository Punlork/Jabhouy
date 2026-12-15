package com.pl.shop.management

import android.content.Context

// Built instead of src/income's worker when FEATURE_INCOME is off, so those
// builds leave out WorkManager altogether (it starts itself on every app
// launch). Nothing queues bank notifications then, so there is nothing to sync.
class BankNotificationSyncWorker private constructor() {
    companion object {
        @Suppress("UNUSED_PARAMETER")
        fun enqueue(context: Context) = Unit
    }
}
