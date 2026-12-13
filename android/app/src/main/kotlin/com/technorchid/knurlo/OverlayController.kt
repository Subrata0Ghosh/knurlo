package com.technorchid.knurlo

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import kotlin.math.abs

/**
 * Shared controller for the context-aware floating pill capsule, expanded quick action pad,
 * software Extra Dim overlay, cross-app Keep Screen Awake window, and battery target alerts.
 *
 * Uses [WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY] whenever
 * [ButtonAccessibilityService] is active so Android OS does NOT post the
 * "displaying over other apps" system notification, and falls back cleanly to
 * TYPE_APPLICATION_OVERLAY when only SYSTEM_ALERT_WINDOW is available.
 */
object OverlayController {

    private val handler = Handler(Looper.getMainLooper())

    private var appContext: Context? = null
    private var floatingPillView: View? = null
    private var pillWindowManager: WindowManager? = null

    private var actionPanelOverlayView: View? = null
    private var panelWindowManager: WindowManager? = null

    private var dimOverlayView: View? = null
    private var dimWindowManager: WindowManager? = null

    private var keepAwakeOverlayView: View? = null
    private var keepAwakeWindowManager: WindowManager? = null

    private var pillParams: WindowManager.LayoutParams? = null
    private var activeLayoutType: Int = -1

    private var isExpanded = false
    private var isDocked = false
    private var isTemporarilyHidden = false
    private var isPaymentShieldActive = false
    private var isManualKeepAwake = false
    private var isTorchOnOverlay = false
    private var currentForegroundPkg: String = ""
    private var lastAppliedProfileKey: String = ""
    private var lastChargingNotifiedLevel = -1
    private var lastLowBatteryNotified = false
    private var lastOverheatNotified = false
    private var systemReceiversRegistered = false
    private var torchCallbackRegistered = false
    private var torchCameraId: String? = null

    private val torchCallback = object : CameraManager.TorchCallback() {
        override fun onTorchModeChanged(cameraId: String, enabled: Boolean) {
            if (torchCameraId == null || torchCameraId == cameraId) {
                torchCameraId = cameraId
                isTorchOnOverlay = enabled
            }
        }
    }

    private val systemEventReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val ctx = context ?: appContext ?: return
            if (intent == null) return
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                // Screen turned off: reset transient expanded UI and temporary keep-awake safely.
                handler.post {
                    collapseActionPanel(ctx)
                    isManualKeepAwake = false
                    removeKeepAwakeOverlayView()
                }
                return
            }
            if (intent.action != Intent.ACTION_BATTERY_CHANGED) return
            val prefs = ctx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
            val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
            val pct = if (level >= 0 && scale > 0) (level * 100 / scale) else return
            val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                status == BatteryManager.BATTERY_STATUS_FULL
            val tempC = intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0

            if (prefs.getBoolean(FloatingOverlayService.KEY_CHARGING_ALERT_ENABLED, false)) {
                if (!isCharging) {
                    lastChargingNotifiedLevel = -1
                } else {
                    val target = prefs.getInt(FloatingOverlayService.KEY_CHARGING_ALERT_TARGET, 90).coerceIn(50, 100)
                    if (pct >= target && lastChargingNotifiedLevel != target) {
                        lastChargingNotifiedLevel = target
                        showChargingAlertNotification(ctx, pct)
                    }
                }
            }

            if (prefs.getBoolean(FloatingOverlayService.KEY_BATTERY_LOW_ALERT_ENABLED, false)) {
                if (!isCharging && pct in 1..15) {
                    if (!lastLowBatteryNotified) {
                        lastLowBatteryNotified = true
                        showBatterySafetyNotification(
                            ctx,
                            id = 1005,
                            title = "Knurlo • Low Battery ($pct%)",
                            body = "Battery is at $pct%. Plug in charger or switch to Sleep/Power Save."
                        )
                    }
                } else if (isCharging || pct > 20) {
                    lastLowBatteryNotified = false
                }
            }

            if (prefs.getBoolean(FloatingOverlayService.KEY_BATTERY_OVERHEAT_ALERT_ENABLED, false)) {
                if (tempC >= 42.0) {
                    if (!lastOverheatNotified) {
                        lastOverheatNotified = true
                        showBatterySafetyNotification(
                            ctx,
                            id = 1006,
                            title = "Knurlo • High Battery Temp (${String.format("%.1f", tempC)}°C)",
                            body = "Battery temperature reached ${String.format("%.1f", tempC)}°C. Consider pausing heavy tasks or fast charging."
                        )
                    }
                } else if (tempC <= 38.0) {
                    lastOverheatNotified = false
                }
            }
        }
    }

    private val idleTimeoutRunnable = Runnable {
        dockToEdge()
    }

    private val manualPauseExpireRunnable = Runnable {
        val ctx = appContext ?: return@Runnable
        ctx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, 0L)
            .apply()
        refreshOverlaysForCurrentState(ctx)
    }

    private val pendingPackageSwitchRunnable = Runnable {
        val ctx = appContext ?: return@Runnable
        val res = ContextProfileConfig.resolveForPackage(ctx, currentForegroundPkg)
        val profileKey = "${res.source}:${res.profile.packageName}:${res.hideFloatingPill}:${res.suppressAllOverlays}:${res.profile.pillSize}:${res.profile.activeOpacity}:${res.profile.autoExtraDim}:${res.profile.autoKeepAwake}"
        if (profileKey != lastAppliedProfileKey || floatingPillView == null) {
            lastAppliedProfileKey = profileKey
            refreshOverlaysForCurrentState(ctx, forceRebuild = true)
        }
    }

    fun isOverlayActive(context: Context): Boolean {
        val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val serviceEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)
        val hasOverlayHost = ButtonAccessibilityService.isRunning() || Settings.canDrawOverlays(context)
        return floatingPillView != null || (serviceEnabled && hasOverlayHost)
    }

    fun isPillViewAttached(): Boolean = floatingPillView != null

    fun isTemporarilyHiddenNow(): Boolean = isTemporarilyHidden

    fun getCurrentForegroundPackage(): String = currentForegroundPkg

    fun getOverlayModeLabel(): String {
        return when (activeLayoutType) {
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY -> "Accessibility Overlay"
            -1 -> "Inactive"
            else -> "System Alert Overlay"
        }
    }

    fun isKeepAwakeActive(): Boolean = keepAwakeOverlayView != null || isManualKeepAwake

    fun setManualKeepAwake(context: Context, enable: Boolean) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            isManualKeepAwake = enable
            updateKeepAwakeOverlay(appCtx)
        }
    }

    fun isTorchOn(): Boolean = isTorchOnOverlay

    fun setOverlayTorch(context: Context, enable: Boolean? = null): Boolean {
        val appCtx = context.applicationContext
        val target = enable ?: !isTorchOnOverlay
        return try {
            val cm = appCtx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val cameraId = cm.cameraIdList.firstOrNull { id ->
                cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            } ?: cm.cameraIdList.firstOrNull()
            if (cameraId != null) {
                cm.setTorchMode(cameraId, target)
                isTorchOnOverlay = target
                true
            } else {
                false
            }
        } catch (e: Exception) {
            ReliabilityEngine.recordError(appCtx, "flashlight", e.localizedMessage ?: "Torch toggle failed")
            false
        }
    }

    fun onForegroundPackageChanged(context: Context, packageName: String) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            if (packageName == currentForegroundPkg) return@post
            currentForegroundPkg = packageName
            handler.removeCallbacks(pendingPackageSwitchRunnable)
            handler.postDelayed(pendingPackageSwitchRunnable, 110L)
        }
    }

    fun onAccessibilityConnected(service: ButtonAccessibilityService) {
        handler.post {
            appContext = service.applicationContext
            ensureBatteryReceiverRegistered(service.applicationContext)
            refreshOverlaysForCurrentState(service.applicationContext, forceRebuild = true)
            FloatingOverlayService.syncState(service.applicationContext)
        }
    }

    fun onAccessibilityDisconnected(context: Context) {
        handler.post {
            val appCtx = context.applicationContext
            appContext = appCtx
            collapseActionPanel(appCtx)
            removePillView()
            removeDimOverlayView()
            removeKeepAwakeOverlayView()
            FloatingOverlayService.syncState(appCtx)
            if (FloatingOverlayService.isServiceRunning) {
                refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
            } else {
                unregisterBatteryReceiver(appCtx)
            }
        }
    }

    fun onOverlayServiceStarted(context: Context) {
        handler.post {
            val appCtx = context.applicationContext
            appContext = appCtx
            ensureBatteryReceiverRegistered(appCtx)
            refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
        }
    }

    fun onOverlayServiceDestroyed(context: Context) {
        handler.post {
            val appCtx = context.applicationContext
            if (ButtonAccessibilityService.isRunning()) {
                refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
            } else {
                unregisterBatteryReceiver(appCtx)
                handler.removeCallbacksAndMessages(null)
                collapseActionPanel(appCtx)
                removePillView()
                removeDimOverlayView()
                removeKeepAwakeOverlayView()
            }
        }
    }

    fun onConfigurationChanged(context: Context, newConfig: Configuration) {
        handler.post {
            val appCtx = context.applicationContext
            appContext = appCtx
            val prefs = appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            val hideInLandscape = prefs.getBoolean(FloatingOverlayService.KEY_HIDE_IN_LANDSCAPE, true)
            if (hideInLandscape) {
                if (newConfig.orientation == Configuration.ORIENTATION_LANDSCAPE) {
                    hideOverlayTemporarily(appCtx)
                } else {
                    restoreOverlay(appCtx)
                }
            } else {
                refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
            }
        }
    }

    fun setPaymentShieldActive(context: Context, active: Boolean) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            if (isPaymentShieldActive == active) return@post
            isPaymentShieldActive = active
            refreshOverlaysForCurrentState(appCtx)
        }
    }

    fun pauseForPayment(context: Context, minutes: Int = 5) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            val until = System.currentTimeMillis() + minutes * 60_000L
            appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, until)
                .apply()
            handler.removeCallbacks(manualPauseExpireRunnable)
            handler.postDelayed(manualPauseExpireRunnable, minutes * 60_000L)
            refreshOverlaysForCurrentState(appCtx)
        }
    }

    fun resumeFromPayment(context: Context) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            handler.removeCallbacks(manualPauseExpireRunnable)
            appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, 0L)
                .apply()
            isPaymentShieldActive = false
            refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
        }
    }

    private val snoozeRestoreRunnable = Runnable {
        appContext?.let { restoreOverlay(it) }
    }

    fun restoreFromSnooze(context: Context) {
        val appCtx = context.applicationContext
        handler.post {
            appContext = appCtx
            handler.removeCallbacks(snoozeRestoreRunnable)
            isTemporarilyHidden = false
            restoreOverlay(appCtx)
            refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
        }
    }

    fun toggleOverlay(context: Context) {
        val appCtx = context.applicationContext
        val prefs = appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val currentState = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)
        val next = !currentState
        if (next) {
            handler.removeCallbacks(snoozeRestoreRunnable)
            isTemporarilyHidden = false
        }
        prefs.edit().putBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, next).apply()
        FloatingOverlayService.syncState(appCtx)
        refreshOverlaysForCurrentState(appCtx, forceRebuild = true)
    }

    fun refreshOverlaysForCurrentState(context: Context, forceRebuild: Boolean = false) {
        val appCtx = context.applicationContext
        appContext = appCtx
        val prefs = appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(appCtx)
        val shieldBlocking = isPaymentShieldActive || manualPause

        if (FloatingOverlayService.isServiceRunning && prefs.getBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, true)) {
            QuickNotificationManager.updateServiceNotification(
                appCtx,
                paymentShieldActive = isPaymentShieldActive,
                manualPaymentPause = manualPause
            )
        } else if (!FloatingOverlayService.isServiceRunning) {
            QuickNotificationManager.cancelServiceNotification(appCtx)
        }

        if (shieldBlocking) {
            collapseActionPanel(appCtx)
            removePillView()
            removeDimOverlayView()
            removeKeepAwakeOverlayView()
            return
        }

        val resolution = if (currentForegroundPkg.isNotBlank()) {
            ContextProfileConfig.resolveForPackage(appCtx, currentForegroundPkg)
        } else {
            ContextProfileConfig.resolveForPackage(appCtx, ContextProfileConfig.DEFAULT_PACKAGE)
        }

        if (resolution.suppressAllOverlays) {
            collapseActionPanel(appCtx)
            removePillView()
            removeDimOverlayView()
            removeKeepAwakeOverlayView()
            return
        }

        val target = resolveOverlayTarget(appCtx)
        val typeChanged = target != null && activeLayoutType != -1 && target.second != activeLayoutType
        if (forceRebuild || typeChanged) {
            collapseActionPanel(appCtx)
            removePillView()
            if (typeChanged) {
                removeDimOverlayView()
                removeKeepAwakeOverlayView()
            }
        }

        val serviceEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)
        if (serviceEnabled && !isTemporarilyHidden && !resolution.hideFloatingPill && target != null) {
            if (floatingPillView == null) {
                initFloatingPill(appCtx, prefs, target.first, target.second, resolution.profile)
            }
        } else {
            collapseActionPanel(appCtx)
            removePillView()
        }

        updateDimOverlay(appCtx, resolution)
        updateKeepAwakeOverlay(appCtx, resolution)
    }

    fun updateDimOverlay(context: Context, resolution: EffectiveProfileResolution? = null) {
        val appCtx = context.applicationContext
        appContext = appCtx
        val prefs = appCtx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(appCtx)
        val res = resolution ?: ContextProfileConfig.resolveForPackage(appCtx, currentForegroundPkg)
        if (isPaymentShieldActive || manualPause || res.suppressAllOverlays) {
            removeDimOverlayView()
            return
        }

        val manualDimEnabled = prefs.getBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, false)
        val profileDimEnabled = res.profile.autoExtraDim
        val enabled = manualDimEnabled || profileDimEnabled
        val opacity = if (manualDimEnabled) {
            prefs.getFloat(FloatingOverlayService.KEY_EXTRA_DIM_OPACITY, 0.35f)
        } else {
            res.profile.extraDimOpacity.toFloat()
        }
        val warmth = prefs.getFloat(FloatingOverlayService.KEY_EXTRA_DIM_WARMTH, 0.0f).coerceIn(0f, 1f)
        val dimColor = blendDimFilterColor(warmth)

        val target = resolveOverlayTarget(appCtx)
        if (enabled && target != null) {
            val (wm, layoutType) = target
            if (dimOverlayView == null) {
                val params = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    layoutType,
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                        WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                    PixelFormat.TRANSLUCENT
                ).apply {
                    alpha = opacity.coerceIn(0.05f, 0.75f)
                }
                val view = View(appCtx).apply {
                    setBackgroundColor(dimColor)
                }
                try {
                    wm.addView(view, params)
                    dimOverlayView = view
                    dimWindowManager = wm
                } catch (e: Exception) {
                    ReliabilityEngine.recordOverlayError(appCtx, e.localizedMessage ?: "Extra Dim attach failed")
                }
            } else {
                dimOverlayView?.setBackgroundColor(dimColor)
                val params = dimOverlayView?.layoutParams as? WindowManager.LayoutParams
                if (params != null) {
                    params.alpha = opacity.coerceIn(0.05f, 0.75f)
                    try {
                        dimWindowManager?.updateViewLayout(dimOverlayView, params)
                    } catch (_: Exception) {
                    }
                }
            }
        } else {
            removeDimOverlayView()
        }
    }

    private fun blendDimFilterColor(warmth: Float): Int {
        val w = warmth.coerceIn(0f, 1f)
        if (w <= 0.01f) return Color.BLACK
        // Blend black dim filter toward warm amber blue-light filter (#C85A00)
        val r = (200f * w).toInt().coerceIn(0, 255)
        val g = (90f * w).toInt().coerceIn(0, 255)
        return Color.rgb(r, g, 0)
    }

    private fun updateKeepAwakeOverlay(context: Context, resolution: EffectiveProfileResolution? = null) {
        val appCtx = context.applicationContext
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(appCtx)
        val res = resolution ?: ContextProfileConfig.resolveForPackage(appCtx, currentForegroundPkg)
        val shouldKeepAwake = !isPaymentShieldActive &&
            !manualPause &&
            !res.suppressAllOverlays &&
            (isManualKeepAwake || res.profile.autoKeepAwake)

        val target = resolveOverlayTarget(appCtx)
        if (shouldKeepAwake && target != null) {
            val (wm, layoutType) = target
            if (keepAwakeOverlayView == null) {
                val params = WindowManager.LayoutParams(
                    1,
                    1,
                    layoutType,
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                        WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                    PixelFormat.TRANSLUCENT
                ).apply {
                    gravity = Gravity.TOP or Gravity.START
                    alpha = 0f
                }
                val view = View(appCtx)
                try {
                    wm.addView(view, params)
                    keepAwakeOverlayView = view
                    keepAwakeWindowManager = wm
                } catch (e: Exception) {
                    ReliabilityEngine.recordError(appCtx, "keep_awake", e.localizedMessage ?: "Keep Awake window failed")
                }
            }
        } else {
            removeKeepAwakeOverlayView()
        }
    }

    private fun resolveOverlayTarget(context: Context): Pair<WindowManager, Int>? {
        val a11y = ButtonAccessibilityService.instance
        if (a11y != null) {
            val wm = a11y.getSystemService(Context.WINDOW_SERVICE) as WindowManager
            return wm to WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
        }
        if (Settings.canDrawOverlays(context)) {
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }
            return wm to type
        }
        return null
    }

    private fun ensureBatteryReceiverRegistered(context: Context) {
        if (!systemReceiversRegistered) {
            try {
                val filter = IntentFilter().apply {
                    addAction(Intent.ACTION_BATTERY_CHANGED)
                    addAction(Intent.ACTION_SCREEN_OFF)
                }
                context.registerReceiver(systemEventReceiver, filter)
                systemReceiversRegistered = true
            } catch (_: Exception) {
            }
        }
        if (!torchCallbackRegistered) {
            try {
                val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
                torchCameraId = cm.cameraIdList.firstOrNull { id ->
                    cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                } ?: cm.cameraIdList.firstOrNull()
                cm.registerTorchCallback(torchCallback, handler)
                torchCallbackRegistered = true
            } catch (_: Exception) {
            }
        }
    }

    private fun unregisterBatteryReceiver(context: Context) {
        if (systemReceiversRegistered) {
            try {
                context.unregisterReceiver(systemEventReceiver)
            } catch (_: Exception) {
            }
            systemReceiversRegistered = false
        }
        if (torchCallbackRegistered) {
            try {
                val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
                cm.unregisterTorchCallback(torchCallback)
            } catch (_: Exception) {
            }
            torchCallbackRegistered = false
        }
    }

    private fun hideOverlayTemporarily(context: Context) {
        isTemporarilyHidden = true
        collapseActionPanel(context)
        floatingPillView?.visibility = View.GONE
    }

    private fun restoreOverlay(context: Context) {
        isTemporarilyHidden = false
        val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        if (isPaymentShieldActive || AppShieldConfig.isManualPaymentPauseActive(context)) return
        if (floatingPillView == null && prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)) {
            refreshOverlaysForCurrentState(context)
        } else {
            floatingPillView?.visibility = View.VISIBLE
            resetIdleTimer()
        }
    }

    private fun getPillPosition(prefs: SharedPreferences): String {
        val saved = prefs.getString(FloatingOverlayService.KEY_PILL_POSITION, null)
        if (saved != null) return saved
        val legacyRight = prefs.getBoolean(FloatingOverlayService.KEY_IS_ON_RIGHT, true)
        return if (legacyRight) "right_edge" else "left_edge"
    }

    private fun isNavBarPosition(pos: String): Boolean {
        return pos == "nav_left" || pos == "nav_center" || pos == "nav_right"
    }

    private fun getPillDimensionsDp(prefs: SharedPreferences, pos: String, profileOverride: AppControlProfile? = null): Pair<Int, Int> {
        val rawSize = profileOverride?.pillSize?.takeIf { it != "inherit" && it.isNotBlank() }
            ?: prefs.getString(FloatingOverlayService.KEY_PILL_SIZE, "medium")
            ?: "medium"
        return if (isNavBarPosition(pos)) {
            when (rawSize) {
                "small" -> Pair(66, 30)
                "large" -> Pair(94, 40)
                else -> Pair(80, 34)
            }
        } else {
            when (rawSize) {
                "small" -> Pair(32, 68)
                "large" -> Pair(44, 92)
                else -> Pair(38, 80)
            }
        }
    }

    private fun getSafeWindowInsets(wm: WindowManager): IntArray {
        // [left, top, right, bottom]
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val insets = wm.currentWindowMetrics.windowInsets.getInsetsIgnoringVisibility(
                    WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()
                )
                intArrayOf(insets.left, insets.top, insets.right, insets.bottom)
            } catch (_: Exception) {
                intArrayOf(0, 0, 0, 0)
            }
        } else {
            intArrayOf(0, 0, 0, 0)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun initFloatingPill(
        context: Context,
        prefs: SharedPreferences,
        wm: WindowManager,
        layoutType: Int,
        profile: AppControlProfile? = null
    ) {
        if (floatingPillView != null) {
            removePillView()
        }
        val screenWidth = getScreenWidth(context, wm)
        val screenHeight = getScreenHeight(context, wm)
        val safeInsets = getSafeWindowInsets(wm)
        val pos = getPillPosition(prefs)
        val (widthDp, heightDp) = getPillDimensionsDp(prefs, pos, profile)
        val widthPx = dpToPx(context, widthDp)
        val heightPx = dpToPx(context, heightDp)

        val navBottomMarginDp = prefs.getInt(FloatingOverlayService.KEY_NAV_BOTTOM_MARGIN_DP, 10).coerceIn(0, 64)
        val edgeYPercent = prefs.getFloat(FloatingOverlayService.KEY_EDGE_Y_PERCENT, 0.36f).coerceIn(0.08f, 0.85f)
        val savedY = prefs.getInt(FloatingOverlayService.KEY_LAST_Y, (screenHeight * edgeYPercent).toInt())

        val minTop = maxOf(dpToPx(context, 24), safeInsets[1] + dpToPx(context, 8))
        val minBottom = maxOf(dpToPx(context, 24), safeInsets[3] + dpToPx(context, 8))

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
            if (isNavBarPosition(pos)) {
                gravity = Gravity.BOTTOM or Gravity.START
                x = when (pos) {
                    "nav_left" -> dpToPx(context, 14) + safeInsets[0]
                    "nav_center" -> (screenWidth - widthPx) / 2
                    else -> screenWidth - widthPx - dpToPx(context, 14) - safeInsets[2]
                }
                y = dpToPx(context, navBottomMarginDp)
            } else {
                gravity = Gravity.TOP or Gravity.START
                x = if (pos == "right_edge") {
                    (screenWidth - widthPx - safeInsets[2]).coerceAtLeast(0)
                } else {
                    safeInsets[0]
                }
                y = savedY.coerceIn(
                    minTop,
                    (screenHeight - heightPx - minBottom).coerceAtLeast(minTop)
                )
            }
        }

        val pill = createPillView(context, prefs, pos, profile)
        pillParams = params
        floatingPillView = pill
        pillWindowManager = wm
        activeLayoutType = layoutType
        setupPillTouchListener(context, pill)

        try {
            wm.addView(pill, params)
            ReliabilityEngine.recordOverlayAttached(context)
            resetIdleTimer()
        } catch (e: Exception) {
            e.printStackTrace()
            ReliabilityEngine.recordOverlayError(context, e.localizedMessage ?: "WindowManager addView failed")
            floatingPillView = null
            pillWindowManager = null
        }
    }

    private fun createPillView(
        context: Context,
        prefs: SharedPreferences,
        pos: String,
        profile: AppControlProfile? = null
    ): View {
        val isNav = isNavBarPosition(pos)
        val (widthDp, heightDp) = getPillDimensionsDp(prefs, pos, profile)
        val widthPx = dpToPx(context, widthDp)
        val heightPx = dpToPx(context, heightDp)

        val frame = LinearLayout(context).apply {
            orientation = if (isNav) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = ViewGroup.LayoutParams(widthPx, heightPx)
            setPadding(dpToPx(context, 5), dpToPx(context, 5), dpToPx(context, 5), dpToPx(context, 5))
        }

        val hasCustomAppProfile = profile != null && profile.packageName != ContextProfileConfig.DEFAULT_PACKAGE
        val bg = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dpToPx(context, 14).toFloat()
            setColor(Color.parseColor("#EE161714"))
            setStroke(
                dpToPx(context, 1),
                Color.parseColor(if (hasCustomAppProfile) "#AA57B882" else "#88F06438")
            )
        }
        frame.background = bg

        val powerIcon = ImageView(context).apply {
            setImageResource(R.drawable.ic_power)
            setColorFilter(Color.parseColor("#F06438"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(context, 15), dpToPx(context, 15))
        }

        val dot = View(context).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor(if (hasCustomAppProfile) "#57B882" else "#B5AEA1"))
            }
            layoutParams = LinearLayout.LayoutParams(dpToPx(context, 3), dpToPx(context, 3)).apply {
                if (isNav) {
                    leftMargin = dpToPx(context, 6)
                    rightMargin = dpToPx(context, 6)
                } else {
                    topMargin = dpToPx(context, 4)
                    bottomMargin = dpToPx(context, 4)
                }
            }
        }

        val volIcon = ImageView(context).apply {
            setImageResource(R.drawable.ic_vol_up)
            setColorFilter(Color.parseColor("#F0ECE1"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(context, 15), dpToPx(context, 15))
        }

        frame.addView(powerIcon)
        frame.addView(dot)
        frame.addView(volIcon)

        val activeOpacity = if (profile != null && profile.activeOpacity >= 0.25) {
            profile.activeOpacity.toFloat().coerceIn(0.3f, 1.0f)
        } else {
            prefs.getFloat(FloatingOverlayService.KEY_ACTIVE_OPACITY, 0.88f)
        }
        frame.alpha = activeOpacity

        return frame
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun setupPillTouchListener(context: Context, view: View) {
        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var isDragging = false
        var lastTapTime: Long = 0

        view.setOnTouchListener { _, event ->
            val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            val params = pillParams ?: return@setOnTouchListener false
            val pos = getPillPosition(prefs)
            val isNav = isNavBarPosition(pos)

            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    handler.removeCallbacks(idleTimeoutRunnable)
                    undockFromEdge(context)

                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    isDragging = false
                    true
                }

                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - initialTouchX
                    val dy = event.rawY - initialTouchY

                    if (abs(dx) > 10 || abs(dy) > 10) {
                        isDragging = true
                    }

                    if (isDragging) {
                        params.x = (initialX + dx).toInt()
                        params.y = if (isNav) {
                            (initialY - dy).toInt().coerceIn(0, dpToPx(context, 120))
                        } else {
                            (initialY + dy).toInt()
                        }
                        try {
                            pillWindowManager?.updateViewLayout(floatingPillView, params)
                        } catch (_: Exception) {
                        }
                    }
                    true
                }

                MotionEvent.ACTION_UP -> {
                    val dx = event.rawX - initialTouchX
                    val dy = event.rawY - initialTouchY
                    val totalMove = abs(dx) + abs(dy)

                    if (!isDragging && totalMove < 15) {
                        val now = System.currentTimeMillis()
                        val doubleTapEnabled = prefs.getBoolean(FloatingOverlayService.KEY_DOUBLE_TAP_LOCK, true)

                        if (doubleTapEnabled && (now - lastTapTime < 320)) {
                            lastTapTime = 0
                            NotificationActionReceiver.triggerHapticFeedback(context)
                            ButtonAccessibilityService.instance?.lockScreen()
                        } else {
                            lastTapTime = now
                            handler.postDelayed({
                                if (lastTapTime == now) {
                                    NotificationActionReceiver.triggerHapticFeedback(context)
                                    toggleActionPanel(context)
                                }
                            }, 200)
                        }
                    } else if (isDragging) {
                        val swipeVolumeEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SWIPE_VOLUME, true)
                        if (swipeVolumeEnabled) {
                            if (!isNav && abs(dx) < 30 && abs(dy) > 60) {
                                adjustVolumeStep(context, raise = dy < 0)
                            } else if (isNav && abs(dy) < 30 && abs(dx) > 60) {
                                adjustVolumeStep(context, raise = dx > 0)
                            }
                        }

                        val screenWidth = getScreenWidth(context, pillWindowManager)
                        if (isNav) {
                            val pillW = floatingPillView?.width ?: dpToPx(context, 80)
                            val centerX = params.x + pillW / 2f
                            val newPos = when {
                                centerX < screenWidth * 0.34f -> "nav_left"
                                centerX > screenWidth * 0.66f -> "nav_right"
                                else -> "nav_center"
                            }
                            val targetX = when (newPos) {
                                "nav_left" -> dpToPx(context, 14)
                                "nav_center" -> (screenWidth - pillW) / 2
                                else -> screenWidth - pillW - dpToPx(context, 14)
                            }
                            animatePillX(targetX)
                            val bottomDp = (params.y / context.resources.displayMetrics.density)
                                .toInt()
                                .coerceIn(0, 64)
                            prefs.edit()
                                .putString(FloatingOverlayService.KEY_PILL_POSITION, newPos)
                                .putInt(FloatingOverlayService.KEY_NAV_BOTTOM_MARGIN_DP, bottomDp)
                                .apply()
                        } else {
                            val snapToRight = params.x > screenWidth / 2
                            val newPos = if (snapToRight) "right_edge" else "left_edge"
                            snapToEdge(context, snapToRight)
                            val screenHeight = getScreenHeight(context, pillWindowManager).coerceAtLeast(1)
                            val yPct = (params.y.toFloat() / screenHeight).coerceIn(0.08f, 0.85f)
                            prefs.edit()
                                .putString(FloatingOverlayService.KEY_PILL_POSITION, newPos)
                                .putInt(FloatingOverlayService.KEY_LAST_Y, params.y)
                                .putFloat(FloatingOverlayService.KEY_EDGE_Y_PERCENT, yPct)
                                .putBoolean(FloatingOverlayService.KEY_IS_ON_RIGHT, snapToRight)
                                .apply()
                        }
                    }

                    resetIdleTimer()
                    true
                }

                else -> false
            }
        }
    }

    private fun adjustVolumeStep(context: Context, raise: Boolean) {
        NotificationActionReceiver.triggerHapticFeedback(context)
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager.adjustVolume(
            if (raise) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER,
            AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
        )
    }

    private fun animatePillX(targetX: Int) {
        val params = pillParams ?: return
        val animator = ValueAnimator.ofInt(params.x, targetX)
        animator.duration = 180
        animator.addUpdateListener { anim ->
            params.x = anim.animatedValue as Int
            try {
                pillWindowManager?.updateViewLayout(floatingPillView, params)
            } catch (_: Exception) {
            }
        }
        animator.start()
    }

    private fun snapToEdge(context: Context, rightSide: Boolean) {
        val screenWidth = getScreenWidth(context, pillWindowManager)
        val pillWidth = floatingPillView?.width ?: dpToPx(context, 38)
        val targetX = if (rightSide) screenWidth - pillWidth else 0
        animatePillX(targetX)
    }

    private fun dockToEdge() {
        val ctx = appContext ?: return
        if (isExpanded || isDocked || isTemporarilyHidden) return
        val prefs = ctx.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(FloatingOverlayService.KEY_AUTO_DOCK_IDLE, true)) return

        isDocked = true
        val dockOpacity = prefs.getFloat(FloatingOverlayService.KEY_DOCK_OPACITY, 0.28f)
        val pos = getPillPosition(prefs)

        if (isNavBarPosition(pos)) {
            floatingPillView?.animate()
                ?.translationY(dpToPx(ctx, 6).toFloat())
                ?.alpha(dockOpacity)
                ?.setDuration(280)
                ?.start()
        } else {
            val isOnRight = (pillParams?.x ?: 0) > getScreenWidth(ctx, pillWindowManager) / 2
            val tuckDistance = if (isOnRight) dpToPx(ctx, 16).toFloat() else -dpToPx(ctx, 16).toFloat()
            floatingPillView?.animate()
                ?.translationX(tuckDistance)
                ?.alpha(dockOpacity)
                ?.setDuration(280)
                ?.start()
        }
    }

    private fun undockFromEdge(context: Context) {
        if (!isDocked) return
        isDocked = false
        val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val activeOpacity = prefs.getFloat(FloatingOverlayService.KEY_ACTIVE_OPACITY, 0.88f)

        floatingPillView?.animate()
            ?.translationX(0f)
            ?.translationY(0f)
            ?.alpha(activeOpacity)
            ?.setDuration(150)
            ?.start()
    }

    private fun resetIdleTimer() {
        handler.removeCallbacks(idleTimeoutRunnable)
        appContext?.let { undockFromEdge(it) }
        handler.postDelayed(idleTimeoutRunnable, 3500)
    }

    private fun toggleActionPanel(context: Context) {
        if (isExpanded) {
            collapseActionPanel(context)
        } else {
            expandActionPanel(context)
        }
    }

    private fun expandActionPanel(context: Context) {
        if (isExpanded || isPaymentShieldActive) return
        val target = resolveOverlayTarget(context) ?: return
        val (wm, layoutType) = target
        isExpanded = true
        handler.removeCallbacks(idleTimeoutRunnable)

        val panelParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT
        )

        val panelView = createActionPanelLayout(context, wm)
        actionPanelOverlayView = panelView
        panelWindowManager = wm

        try {
            wm.addView(panelView, panelParams)
        } catch (e: Exception) {
            e.printStackTrace()
            actionPanelOverlayView = null
            panelWindowManager = null
            isExpanded = false
        }
    }

    private fun collapseActionPanel(context: Context) {
        if (!isExpanded) return
        isExpanded = false
        actionPanelOverlayView?.let {
            try {
                panelWindowManager?.removeView(it)
            } catch (_: Exception) {
            }
            actionPanelOverlayView = null
            panelWindowManager = null
        }
        resetIdleTimer()
    }

    private fun createActionPanelLayout(context: Context, wm: WindowManager): View {
        val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

        val root = FrameLayout(context).apply {
            setBackgroundColor(Color.parseColor("#44000000"))
            setOnClickListener { collapseActionPanel(context) }
        }

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(context, 16).toFloat()
                setColor(Color.parseColor("#F61D1F1B"))
                setStroke(dpToPx(context, 1), Color.parseColor("#2E312B"))
            }
            setPadding(dpToPx(context, 14), dpToPx(context, 14), dpToPx(context, 14), dpToPx(context, 14))
            elevation = dpToPx(context, 12).toFloat()
            setOnClickListener {}
        }

        val pos = getPillPosition(prefs)
        val isNav = isNavBarPosition(pos)
        val screenHeight = getScreenHeight(context, wm)
        val screenWidth = getScreenWidth(context, wm)

        val cardLayoutParams = FrameLayout.LayoutParams(
            dpToPx(context, 280),
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            if (isNav) {
                gravity = when (pos) {
                    "nav_left" -> Gravity.BOTTOM or Gravity.START
                    "nav_center" -> Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
                    else -> Gravity.BOTTOM or Gravity.END
                }
                bottomMargin = dpToPx(context, prefs.getInt(FloatingOverlayService.KEY_NAV_BOTTOM_MARGIN_DP, 10) + 54)
                if (pos == "nav_left") leftMargin = dpToPx(context, 14)
                if (pos == "nav_right") rightMargin = dpToPx(context, 14)
            } else {
                val isOnRight = pos == "right_edge" || (pillParams?.x ?: 0) > screenWidth / 2
                gravity = if (isOnRight) (Gravity.TOP or Gravity.END) else (Gravity.TOP or Gravity.START)
                topMargin = (pillParams?.y ?: dpToPx(context, 80)).coerceIn(
                    dpToPx(context, 40),
                    (screenHeight - dpToPx(context, 390)).coerceAtLeast(dpToPx(context, 60))
                )
                if (isOnRight) rightMargin = dpToPx(context, 16) else leftMargin = dpToPx(context, 16)
            }
        }
        card.layoutParams = cardLayoutParams

        val resolution = if (currentForegroundPkg.isNotBlank()) {
            ContextProfileConfig.resolveForPackage(context, currentForegroundPkg)
        } else {
            ContextProfileConfig.resolveForPackage(context, ContextProfileConfig.DEFAULT_PACKAGE)
        }
        val activeProfile = resolution.profile
        val isCustomApp = activeProfile.packageName != ContextProfileConfig.DEFAULT_PACKAGE

        val headerRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dpToPx(context, 4), 0, dpToPx(context, 4), dpToPx(context, 10))
        }
        val headerTitle = TextView(context).apply {
            text = if (isCustomApp) {
                "${activeProfile.appName} • ${activeProfile.preset.uppercase()}"
            } else {
                "Knurlo Controls"
            }
            textSize = 12.5f
            setTextColor(Color.parseColor(if (isCustomApp) "#57B882" else "#B5AEA1"))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f)
        }
        val closeBtn = ImageView(context).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.parseColor("#B5AEA1"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(context, 18), dpToPx(context, 18))
            setOnClickListener { collapseActionPanel(context) }
        }
        headerRow.addView(headerTitle)
        headerRow.addView(closeBtn)
        card.addView(headerRow)

        val enabledActions = activeProfile.actions.filter { it.enabled }
        val rows = enabledActions.chunked(3)
        for ((rowIdx, rowItems) in rows.withIndex()) {
            val rowLayout = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(
                    0,
                    dpToPx(context, 2),
                    0,
                    dpToPx(context, if (rowIdx == rows.lastIndex) 2 else 8)
                )
            }
            for (actionItem in rowItems) {
                rowLayout.addView(
                    buildDynamicActionButton(context, prefs, audioManager, actionItem.id)
                )
            }
            card.addView(rowLayout)
        }

        if (enabledActions.isEmpty()) {
            val emptyHint = TextView(context).apply {
                text = "All actions disabled for this profile."
                textSize = 12f
                gravity = Gravity.CENTER
                setTextColor(Color.parseColor("#B5AEA1"))
                setPadding(0, dpToPx(context, 12), 0, dpToPx(context, 12))
            }
            card.addView(emptyHint)
        }

        root.addView(card)
        return root
    }

    private fun buildDynamicActionButton(
        context: Context,
        prefs: SharedPreferences,
        audioManager: AudioManager,
        actionId: String
    ): View {
        val dimActive = prefs.getBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, false)
        val awakeActive = isKeepAwakeActive()
        val torchActive = isTorchOnOverlay

        return when (actionId) {
            "lock" -> createActionButton(
                context, R.drawable.ic_lock, "Lock",
                Color.parseColor("#F06438"), Color.parseColor("#252822")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.lockScreen()
            }
            "power" -> createActionButton(
                context, R.drawable.ic_power, "Power",
                Color.parseColor("#EF6B73"), Color.parseColor("#282020")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.showPowerMenu()
            }
            "screenshot" -> createActionButton(
                context, R.drawable.ic_screenshot, "Shot",
                Color.parseColor("#57B882"), Color.parseColor("#1D2721")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.takeScreenshot()
            }
            "volume_down" -> createActionButton(
                context, R.drawable.ic_vol_down, "Vol -",
                Color.parseColor("#F0ECE1"), Color.parseColor("#252822")
            ) {
                adjustVolumeStep(context, raise = false)
            }
            "volume_up" -> createActionButton(
                context, R.drawable.ic_vol_up, "Vol +",
                Color.parseColor("#F06438"), Color.parseColor("#252822")
            ) {
                adjustVolumeStep(context, raise = true)
            }
            "volume_mute" -> createActionButton(
                context, R.drawable.ic_vol_mute, "Mute",
                Color.parseColor("#E3A857"), Color.parseColor("#27241D")
            ) {
                NotificationActionReceiver.triggerHapticFeedback(context)
                audioManager.adjustVolume(AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI)
            }
            "volume_panel" -> createActionButton(
                context, R.drawable.ic_vol_up, "Panel",
                Color.parseColor("#5E86D6"), Color.parseColor("#1D232E")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    try {
                        context.startActivity(Intent(Settings.Panel.ACTION_VOLUME).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        })
                    } catch (_: Exception) {
                        audioManager.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                    }
                } else {
                    audioManager.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                }
            }
            "extra_dim" -> createActionButton(
                context,
                android.R.drawable.ic_menu_view,
                if (dimActive) "Dim ON" else "Extra Dim",
                Color.parseColor(if (dimActive) "#C792F5" else "#B5AEA1"),
                Color.parseColor(if (dimActive) "#2B2135" else "#252822")
            ) {
                NotificationActionReceiver.triggerHapticFeedback(context)
                val next = !prefs.getBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, false)
                prefs.edit().putBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, next).apply()
                updateDimOverlay(context)
                collapseActionPanel(context)
            }
            "keep_awake" -> createActionButton(
                context,
                android.R.drawable.ic_menu_recent_history,
                if (awakeActive) "Awake ON" else "Awake",
                Color.parseColor(if (awakeActive) "#57B882" else "#B5AEA1"),
                Color.parseColor(if (awakeActive) "#1D2721" else "#252822")
            ) {
                NotificationActionReceiver.triggerHapticFeedback(context)
                setManualKeepAwake(context, !awakeActive)
                collapseActionPanel(context)
            }
            "flashlight" -> createActionButton(
                context,
                android.R.drawable.ic_menu_compass,
                if (torchActive) "Torch ON" else "Torch",
                Color.parseColor(if (torchActive) "#E3A857" else "#B5AEA1"),
                Color.parseColor(if (torchActive) "#2A2417" else "#252822")
            ) {
                NotificationActionReceiver.triggerHapticFeedback(context)
                setOverlayTorch(context)
                collapseActionPanel(context)
            }
            "pay_safe" -> createActionButton(
                context, android.R.drawable.ic_lock_idle_lock, "Pay Safe",
                Color.parseColor("#5E86D6"), Color.parseColor("#1D232E")
            ) {
                collapseActionPanel(context)
                pauseForPayment(context, 5)
            }
            "nav_back" -> createActionButton(
                context, android.R.drawable.ic_media_rew, "Back",
                Color.parseColor("#F0ECE1"), Color.parseColor("#252822")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.performBack()
            }
            "nav_home" -> createActionButton(
                context, android.R.drawable.ic_menu_myplaces, "Home",
                Color.parseColor("#57B882"), Color.parseColor("#1D2721")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.goHome()
            }
            "nav_recents" -> createActionButton(
                context, android.R.drawable.ic_menu_agenda, "Recents",
                Color.parseColor("#5E86D6"), Color.parseColor("#1D232E")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.openRecents()
            }
            "notif_shade" -> createActionButton(
                context, android.R.drawable.ic_menu_sort_by_size, "Alerts",
                Color.parseColor("#E3A857"), Color.parseColor("#27241D")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.openNotifications()
            }
            "quick_settings" -> createActionButton(
                context, android.R.drawable.ic_menu_manage, "Quick Set",
                Color.parseColor("#C792F5"), Color.parseColor("#2B2135")
            ) {
                collapseActionPanel(context)
                NotificationActionReceiver.triggerHapticFeedback(context)
                ButtonAccessibilityService.instance?.openQuickSettings()
            }
            else -> createActionButton(
                context, android.R.drawable.ic_lock_power_off, "Hide 30m",
                Color.parseColor("#B5AEA1"), Color.parseColor("#252822")
            ) {
                collapseActionPanel(context)
                hideOverlayTemporarily(context)
                handler.removeCallbacks(snoozeRestoreRunnable)
                handler.postDelayed(snoozeRestoreRunnable, 30 * 60 * 1000L)
            }
        }
    }

    private fun createActionButton(
        context: Context,
        iconRes: Int,
        label: String,
        accentColor: Int,
        bgColor: Int,
        onClick: () -> Unit
    ): View {
        return LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f).apply {
                marginEnd = dpToPx(context, 4)
                marginStart = dpToPx(context, 4)
            }
            setPadding(dpToPx(context, 6), dpToPx(context, 10), dpToPx(context, 6), dpToPx(context, 10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(context, 14).toFloat()
                setColor(bgColor)
            }

            val icon = ImageView(context).apply {
                setImageResource(iconRes)
                setColorFilter(accentColor)
                layoutParams = LinearLayout.LayoutParams(dpToPx(context, 22), dpToPx(context, 22))
            }

            val text = TextView(context).apply {
                this.text = label
                textSize = 11f
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = dpToPx(context, 4)
                }
            }

            addView(icon)
            addView(text)
            setOnClickListener { onClick() }
        }
    }

    private fun removePillView() {
        floatingPillView?.let {
            try {
                pillWindowManager?.removeView(it)
            } catch (_: Exception) {
            }
            floatingPillView = null
            pillWindowManager = null
        }
    }

    private fun removeDimOverlayView() {
        dimOverlayView?.let {
            try {
                dimWindowManager?.removeView(it)
            } catch (_: Exception) {
            }
            dimOverlayView = null
            dimWindowManager = null
        }
    }

    private fun removeKeepAwakeOverlayView() {
        keepAwakeOverlayView?.let {
            try {
                keepAwakeWindowManager?.removeView(it)
            } catch (_: Exception) {
            }
            keepAwakeOverlayView = null
            keepAwakeWindowManager = null
        }
    }

    private fun showChargingAlertNotification(context: Context, levelPct: Int) {
        showBatterySafetyNotification(
            context,
            id = 1003,
            title = "Knurlo • Battery at $levelPct%",
            body = "Your charging target ($levelPct%) has been reached."
        )
    }

    private fun showBatterySafetyNotification(context: Context, id: Int, title: String, body: String) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val chId = "modemint_charging_alerts"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    chId,
                    "Battery & Charging Alerts",
                    NotificationManager.IMPORTANCE_DEFAULT
                )
                nm.createNotificationChannel(channel)
            }
            val notif = NotificationCompat.Builder(context, chId)
                .setSmallIcon(R.drawable.ic_stat_button)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .build()
            nm.notify(id, notif)
        } catch (_: Exception) {
        }
    }

    private fun getScreenWidth(context: Context, wm: WindowManager?): Int {
        val manager = wm ?: (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            manager.currentWindowMetrics.bounds.width()
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            manager.defaultDisplay.getMetrics(metrics)
            metrics.widthPixels
        }
    }

    private fun getScreenHeight(context: Context, wm: WindowManager?): Int {
        val manager = wm ?: (context.getSystemService(Context.WINDOW_SERVICE) as WindowManager)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            manager.currentWindowMetrics.bounds.height()
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            manager.defaultDisplay.getMetrics(metrics)
            metrics.heightPixels
        }
    }

    private fun dpToPx(context: Context, dp: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp.toFloat(),
            context.resources.displayMetrics
        ).toInt()
    }
}
