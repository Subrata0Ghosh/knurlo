package com.technorchid.knurlo

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings

/**
 * Foreground service hosting the persistent Quick Controls shade notification
 * (Vol -, Vol +, Lock, Power, Pay Safe) and acting as the overlay lifecycle
 * fallback when Accessibility Service is disabled.
 *
 * When Accessibility Service is active, overlays render via TYPE_ACCESSIBILITY_OVERLAY
 * inside [OverlayController], so toggling the Quick Notification OFF stops this
 * foreground service cleanly and removes both notifications without breaking controls.
 */
class FloatingOverlayService : Service() {

    companion object {
        const val PREFS_NAME = "button_assistant_prefs"
        const val KEY_SERVICE_ENABLED = "service_enabled"
        const val KEY_NOTIFICATION_ENABLED = "notification_enabled"
        const val KEY_HIDE_IN_LANDSCAPE = "hide_in_landscape"
        const val KEY_AUTO_DOCK_IDLE = "auto_dock_idle"
        const val KEY_DOCK_OPACITY = "dock_opacity"
        const val KEY_ACTIVE_OPACITY = "active_opacity"
        const val KEY_PILL_SIZE = "pill_size" // small, medium, large
        const val KEY_PILL_POSITION = "pill_position" // left_edge, right_edge, nav_left, nav_center, nav_right
        const val KEY_NAV_BOTTOM_MARGIN_DP = "nav_bottom_margin_dp"
        const val KEY_EDGE_Y_PERCENT = "edge_y_percent" // 0.10f .. 0.85f
        const val KEY_LAST_Y = "last_y_pos"
        const val KEY_IS_ON_RIGHT = "is_on_right"
        const val KEY_DOUBLE_TAP_LOCK = "double_tap_lock"
        const val KEY_SWIPE_VOLUME = "swipe_volume"
        const val KEY_EXTRA_DIM_ENABLED = "extra_dim_enabled"
        const val KEY_EXTRA_DIM_OPACITY = "extra_dim_opacity"
        const val KEY_EXTRA_DIM_WARMTH = "extra_dim_warmth"
        const val KEY_PAD_SHOW_LOCK = "pad_show_lock"
        const val KEY_PAD_SHOW_POWER = "pad_show_power"
        const val KEY_PAD_SHOW_VOLUME = "pad_show_volume"
        const val KEY_PAD_SHOW_SCREENSHOT = "pad_show_screenshot"
        const val KEY_PAD_SHOW_PAYSAFE = "pad_show_paysafe"
        const val KEY_PAD_SHOW_HIDE = "pad_show_hide"
        const val KEY_CHARGING_ALERT_ENABLED = "charging_alert_enabled"
        const val KEY_CHARGING_ALERT_TARGET = "charging_alert_target"
        const val KEY_BATTERY_LOW_ALERT_ENABLED = "battery_low_alert_enabled"
        const val KEY_BATTERY_OVERHEAT_ALERT_ENABLED = "battery_overheat_alert_enabled"

        @Volatile
        var isServiceRunning = false
            private set

        @Volatile
        var instance: FloatingOverlayService? = null
            private set

        fun needsForegroundService(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val notifEnabled = prefs.getBoolean(KEY_NOTIFICATION_ENABLED, true)
            val serviceEnabled = prefs.getBoolean(KEY_SERVICE_ENABLED, false)
            val extraDimEnabled = prefs.getBoolean(KEY_EXTRA_DIM_ENABLED, false)
            val chargingAlertEnabled = prefs.getBoolean(KEY_CHARGING_ALERT_ENABLED, false) ||
                prefs.getBoolean(KEY_BATTERY_LOW_ALERT_ENABLED, false) ||
                prefs.getBoolean(KEY_BATTERY_OVERHEAT_ALERT_ENABLED, false)
            val a11yRunning = ButtonAccessibilityService.isRunning()

            val needNotifService = notifEnabled && (serviceEnabled || a11yRunning || extraDimEnabled || chargingAlertEnabled)
            val needFallbackService = !a11yRunning && Settings.canDrawOverlays(context) && (serviceEnabled || extraDimEnabled || chargingAlertEnabled)
            return needNotifService || needFallbackService
        }

        fun syncState(context: Context) {
            val appCtx = context.applicationContext
            if (needsForegroundService(appCtx)) {
                if (!isServiceRunning) {
                    startService(appCtx)
                } else {
                    OverlayController.refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
                }
            } else {
                if (isServiceRunning) {
                    stopService(appCtx)
                }
                QuickNotificationManager.cancelServiceNotification(appCtx)
                OverlayController.refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
            }
        }

        fun startService(context: Context) {
            val intent = Intent(context, FloatingOverlayService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stopService(context: Context) {
            val intent = Intent(context, FloatingOverlayService::class.java)
            context.stopService(intent)
        }

        fun toggleOverlay(context: Context) {
            OverlayController.toggleOverlay(context)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isServiceRunning = true
        instance = this

        QuickNotificationManager.createNotificationChannel(this)
        val manualPaused = AppShieldConfig.isManualPaymentPauseActive(this)
        val notification = QuickNotificationManager.buildNotification(
            this,
            paymentShieldActive = false,
            manualPaymentPause = manualPaused
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                QuickNotificationManager.NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(QuickNotificationManager.NOTIFICATION_ID, notification)
        }

        OverlayController.onOverlayServiceStarted(this)
        FocusTimerManager.syncServiceCheck(this)
    }

    private val focusHandler = Handler(Looper.getMainLooper())
    private val focusCheckRunnable = object : Runnable {
        override fun run() {
            val nextDelay = FocusTimerManager.tickServiceCheck(this@FloatingOverlayService)
            if (nextDelay > 0L) {
                focusHandler.postDelayed(this, nextDelay)
            }
        }
    }

    fun scheduleFocusCompletionCheck(endMs: Long) {
        focusHandler.removeCallbacks(focusCheckRunnable)
        val delay = (endMs - System.currentTimeMillis()).coerceIn(100L, 1000L)
        focusHandler.postDelayed(focusCheckRunnable, delay)
    }

    fun cancelFocusCompletionCheck() {
        focusHandler.removeCallbacks(focusCheckRunnable)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!needsForegroundService(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
        return START_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        OverlayController.onConfigurationChanged(this, newConfig)
    }

    fun setPaymentShieldActive(active: Boolean, paymentPackage: String?) {
        OverlayController.setPaymentShieldActive(this, active)
    }

    fun pauseForPayment(minutes: Int = 5) {
        OverlayController.pauseForPayment(this, minutes)
    }

    fun resumeFromPayment() {
        OverlayController.resumeFromPayment(this)
    }

    fun refreshOverlaysForCurrentState(forceRebuild: Boolean = false) {
        OverlayController.refreshOverlaysForCurrentState(this, forceRebuild)
    }

    fun updateDimOverlay() {
        OverlayController.updateDimOverlay(this)
    }

    override fun onDestroy() {
        focusHandler.removeCallbacks(focusCheckRunnable)
        isServiceRunning = false
        if (instance == this) {
            instance = null
        }
        QuickNotificationManager.cancelServiceNotification(this)
        OverlayController.onOverlayServiceDestroyed(this)
        super.onDestroy()
    }
}
