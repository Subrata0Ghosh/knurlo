package com.minimal.buttonassistant.button_assistant

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Settings

/**
 * Ensures floating button controls and scheduled wallpaper rotation resume after reboot.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            val isEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)

            if (isEnabled && Settings.canDrawOverlays(context)) {
                FloatingOverlayService.startService(context)
            }

            if (prefs.getBoolean(WallpaperHelper.KEY_WP_ENABLED, false)) {
                WallpaperHelper.scheduleAlarm(context)
            }
        }
    }
}
