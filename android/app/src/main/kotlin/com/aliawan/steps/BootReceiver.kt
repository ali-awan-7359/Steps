package com.aliawan.steps

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Resumes counting after a restart or an app update. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> StepService.start(context)
        }
    }
}
