package com.technorchid.knurlo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.util.concurrent.Executors

/**
 * Background receiver triggered by AlarmManager to rotate or apply day-wise wallpaper.
 */
class WallpaperChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val prefs = AppShieldConfig.prefs(context)
        if (!prefs.getBoolean(WallpaperHelper.KEY_WP_ENABLED, false)) return

        val pendingResult = goAsync()
        Executors.newSingleThreadExecutor().execute {
            try {
                val appCtx = context.applicationContext
                WallpaperHelper.applyNextWallpaper(appCtx)
                WallpaperHelper.updateNextScheduledTimestamp(appCtx)
            } finally {
                pendingResult.finish()
            }
        }
    }
}
