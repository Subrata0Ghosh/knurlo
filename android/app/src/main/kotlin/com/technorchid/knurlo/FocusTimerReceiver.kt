package com.technorchid.knurlo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Triggered by AlarmManager when an active Focus or Break countdown reaches 00:00
 * while Knurlo is backgrounded, the screen is locked, or the app process was stopped.
 */
class FocusTimerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val appCtx = context.applicationContext
        val pendingResult = goAsync()
        try {
            FocusTimerManager.onAlarmFired(appCtx, postNotification = true)
        } finally {
            pendingResult.finish()
        }
    }
}
