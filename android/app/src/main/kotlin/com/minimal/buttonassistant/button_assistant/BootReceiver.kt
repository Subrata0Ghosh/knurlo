package com.minimal.buttonassistant.button_assistant

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Settings

/**
 * Ensures that if the user's physical buttons are dead, they don't get stranded after phone reboots.
 * Automatically restarts the Floating Button / Notification controls on device boot if previously enabled.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            val isEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)

            if (isEnabled && Settings.canDrawOverlays(context)) {
                FloatingOverlayService.startService(context)
            }
        }
    }
}
