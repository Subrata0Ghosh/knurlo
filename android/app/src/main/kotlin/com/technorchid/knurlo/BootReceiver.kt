package com.technorchid.knurlo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Ensures floating button controls and scheduled wallpaper rotation resume cleanly
 * after device reboot or app package upgrade without running an aggressive watchdog.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED || action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            val appCtx = context.applicationContext
            val prefs = appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putLong(ReliabilityEngine.KEY_BOOT_RECOVERY_MS, System.currentTimeMillis()).apply()
            FloatingOverlayService.syncState(appCtx)

            if (prefs.getBoolean(WallpaperHelper.KEY_WP_ENABLED, false)) {
                WallpaperHelper.scheduleAlarm(appCtx)
            }
            FocusTimerManager.rescheduleOnBoot(appCtx)
        }
    }
}
