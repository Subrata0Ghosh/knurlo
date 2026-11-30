package com.minimal.buttonassistant.button_assistant

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.*
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import kotlin.math.abs

/**
 * Foreground service displaying the minimal floating assistive pill and
 * expanded quick controls, with:
 * 1. Payment & Banking Shield: completely removes all overlay windows when PhonePe/Paytm/UPI open.
 * 2. Flexible Positioning: Left Edge, Right Edge, and Mobile Nav Bar (Left / Center / Right).
 * 3. Fullscreen & Gaming Safeguards: Auto-hide in landscape, smart idle docking, 30-min snooze.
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
        const val KEY_PAD_SHOW_LOCK = "pad_show_lock"
        const val KEY_PAD_SHOW_POWER = "pad_show_power"
        const val KEY_PAD_SHOW_VOLUME = "pad_show_volume"
        const val KEY_PAD_SHOW_SCREENSHOT = "pad_show_screenshot"
        const val KEY_PAD_SHOW_PAYSAFE = "pad_show_paysafe"
        const val KEY_PAD_SHOW_HIDE = "pad_show_hide"
        const val KEY_CHARGING_ALERT_ENABLED = "charging_alert_enabled"
        const val KEY_CHARGING_ALERT_TARGET = "charging_alert_target"

        @Volatile
        var isServiceRunning = false
            private set

        @Volatile
        var instance: FloatingOverlayService? = null
            private set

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
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val currentState = prefs.getBoolean(KEY_SERVICE_ENABLED, false)
            prefs.edit().putBoolean(KEY_SERVICE_ENABLED, !currentState).apply()
            if (!currentState) {
                startService(context)
            } else {
                stopService(context)
            }
        }
    }

    private lateinit var windowManager: WindowManager
    private lateinit var audioManager: AudioManager
    private lateinit var prefs: SharedPreferences

    private var floatingPillView: View? = null
    private var actionPanelOverlayView: View? = null
    private var dimOverlayView: View? = null

    private lateinit var pillParams: WindowManager.LayoutParams
    private val handler = Handler(Looper.getMainLooper())

    private var isExpanded = false
    private var isDocked = false
    private var isTemporarilyHidden = false
    private var isPaymentShieldActive = false
    private var lastChargingNotifiedLevel = -1

    private val batteryReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            if (!prefs.getBoolean(KEY_CHARGING_ALERT_ENABLED, false)) return

            val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                status == BatteryManager.BATTERY_STATUS_FULL
            if (!isCharging) {
                lastChargingNotifiedLevel = -1
                return
            }

            val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
            val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
            val pct = if (level >= 0 && scale > 0) (level * 100 / scale) else return
            val target = prefs.getInt(KEY_CHARGING_ALERT_TARGET, 90).coerceIn(50, 100)

            if (pct >= target && lastChargingNotifiedLevel != target) {
                lastChargingNotifiedLevel = target
                showChargingAlertNotification(pct)
            }
        }
    }

    private val idleTimeoutRunnable = Runnable {
        dockToEdge()
    }

    private val manualPauseExpireRunnable = Runnable {
        prefs.edit().putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, 0L).apply()
        refreshOverlaysForCurrentState()
        try {
            registerReceiver(batteryReceiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } catch (_: Exception) {
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isServiceRunning = true
        instance = this
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        QuickNotificationManager.createNotificationChannel(this)
        val manualPaused = AppShieldConfig.isManualPaymentPauseActive(this)
        val notification = QuickNotificationManager.buildNotification(
            this,
            paymentShieldActive = isPaymentShieldActive,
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

        refreshOverlaysForCurrentState()
        try {
            registerReceiver(batteryReceiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } catch (_: Exception) {
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        refreshOverlaysForCurrentState(forceRebuild = true)
        return START_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        val hideInLandscape = prefs.getBoolean(KEY_HIDE_IN_LANDSCAPE, true)
        if (hideInLandscape) {
            if (newConfig.orientation == Configuration.ORIENTATION_LANDSCAPE) {
                hideOverlayTemporarily()
            } else {
                restoreOverlay()
            }
        } else {
            refreshOverlaysForCurrentState(forceRebuild = true)
        }
    }

    /**
     * Called by ButtonAccessibilityService when a payment/banking app enters or leaves foreground.
     * Completely removes all overlay windows from WindowManager so FLAG_WINDOW_IS_OBSCURED never triggers.
     */
    fun setPaymentShieldActive(active: Boolean, paymentPackage: String?) {
        handler.post {
            if (isPaymentShieldActive == active) return@post
            isPaymentShieldActive = active
            refreshOverlaysForCurrentState()
        }
    }

    fun pauseForPayment(minutes: Int = 5) {
        handler.post {
            val until = System.currentTimeMillis() + minutes * 60_000L
            prefs.edit().putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, until).apply()
            handler.removeCallbacks(manualPauseExpireRunnable)
            handler.postDelayed(manualPauseExpireRunnable, minutes * 60_000L)
            refreshOverlaysForCurrentState()
        }
    }

    fun resumeFromPayment() {
        handler.post {
            handler.removeCallbacks(manualPauseExpireRunnable)
            prefs.edit().putLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, 0L).apply()
            isPaymentShieldActive = false
            refreshOverlaysForCurrentState(forceRebuild = true)
        }
    }

    fun refreshOverlaysForCurrentState(forceRebuild: Boolean = false) {
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(this)
        val shieldBlocking = isPaymentShieldActive || manualPause

        QuickNotificationManager.updateServiceNotification(
            this,
            paymentShieldActive = isPaymentShieldActive,
            manualPaymentPause = manualPause
        )

        if (shieldBlocking) {
            // Physically detach ALL overlay windows so PhonePe/Paytm see zero overlays
            collapseActionPanel()
            removePillView()
            removeDimOverlayView()
            return
        }

        if (forceRebuild) {
            collapseActionPanel()
            removePillView()
        }

        val serviceEnabled = prefs.getBoolean(KEY_SERVICE_ENABLED, false)
        if (serviceEnabled && !isTemporarilyHidden && Settings.canDrawOverlays(this)) {
            if (floatingPillView == null) {
                initFloatingPill()
            }
        } else {
            removePillView()
        }

        updateDimOverlay()
    }

    private fun hideOverlayTemporarily() {
        isTemporarilyHidden = true
        collapseActionPanel()
        floatingPillView?.visibility = View.GONE
    }

    private fun restoreOverlay() {
        isTemporarilyHidden = false
        if (isPaymentShieldActive || AppShieldConfig.isManualPaymentPauseActive(this)) return
        if (floatingPillView == null && prefs.getBoolean(KEY_SERVICE_ENABLED, false)) {
            initFloatingPill()
        } else {
            floatingPillView?.visibility = View.VISIBLE
            resetIdleTimer()
        }
    }

    private fun getPillPosition(): String {
        val saved = prefs.getString(KEY_PILL_POSITION, null)
        if (saved != null) return saved
        val legacyRight = prefs.getBoolean(KEY_IS_ON_RIGHT, true)
        return if (legacyRight) "right_edge" else "left_edge"
    }

    private fun isNavBarPosition(pos: String): Boolean {
        return pos == "nav_left" || pos == "nav_center" || pos == "nav_right"
    }

    private fun getPillDimensionsDp(pos: String): Pair<Int, Int> {
        val sizePref = prefs.getString(KEY_PILL_SIZE, "medium") ?: "medium"
        return if (isNavBarPosition(pos)) {
            when (sizePref) {
                "small" -> Pair(66, 30)
                "large" -> Pair(94, 40)
                else -> Pair(80, 34)
            }
        } else {
            when (sizePref) {
                "small" -> Pair(32, 68)
                "large" -> Pair(44, 92)
                else -> Pair(38, 80)
            }
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun initFloatingPill() {
        if (!Settings.canDrawOverlays(this)) return

        val screenWidth = getScreenWidth()
        val screenHeight = getScreenHeight()
        val pos = getPillPosition()
        val (widthDp, heightDp) = getPillDimensionsDp(pos)
        val widthPx = dpToPx(widthDp)
        val heightPx = dpToPx(heightDp)

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val navBottomMarginDp = prefs.getInt(KEY_NAV_BOTTOM_MARGIN_DP, 10).coerceIn(0, 64)
        val edgeYPercent = prefs.getFloat(KEY_EDGE_Y_PERCENT, 0.36f).coerceIn(0.08f, 0.85f)
        val savedY = prefs.getInt(KEY_LAST_Y, (screenHeight * edgeYPercent).toInt())

        pillParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (isNavBarPosition(pos)) {
                gravity = Gravity.BOTTOM or Gravity.START
                x = when (pos) {
                    "nav_left" -> dpToPx(14)
                    "nav_center" -> (screenWidth - widthPx) / 2
                    else -> screenWidth - widthPx - dpToPx(14) // nav_right
                }
                y = dpToPx(navBottomMarginDp)
            } else {
                gravity = Gravity.TOP or Gravity.START
                x = if (pos == "right_edge") screenWidth - widthPx else 0
                y = savedY.coerceIn(dpToPx(36), (screenHeight - heightPx - dpToPx(40)).coerceAtLeast(dpToPx(40)))
            }
        }

        val pill = createPillView(pos)
        floatingPillView = pill
        setupPillTouchListener(pill)

        try {
            windowManager.addView(pill, pillParams)
            resetIdleTimer()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun createPillView(pos: String): View {
        val isNav = isNavBarPosition(pos)
        val (widthDp, heightDp) = getPillDimensionsDp(pos)
        val widthPx = dpToPx(widthDp)
        val heightPx = dpToPx(heightDp)

        val frame = LinearLayout(this).apply {
            orientation = if (isNav) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = ViewGroup.LayoutParams(widthPx, heightPx)
            setPadding(dpToPx(5), dpToPx(5), dpToPx(5), dpToPx(5))
        }

        val bg = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dpToPx(18).toFloat()
            setColor(Color.parseColor("#EE091326"))
            setStroke(dpToPx(1), Color.parseColor("#6635DDAA"))
        }
        frame.background = bg

        val powerIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_power)
            setColorFilter(Color.parseColor("#20BFC6"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(15), dpToPx(15))
        }

        val dot = View(this).apply {
            val dotBg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#9BAAC0"))
            }
            background = dotBg
            layoutParams = LinearLayout.LayoutParams(dpToPx(3), dpToPx(3)).apply {
                if (isNav) {
                    leftMargin = dpToPx(6)
                    rightMargin = dpToPx(6)
                } else {
                    topMargin = dpToPx(4)
                    bottomMargin = dpToPx(4)
                }
            }
        }

        val volIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_vol_up)
            setColorFilter(Color.parseColor("#35DDAA"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(15), dpToPx(15))
        }

        frame.addView(powerIcon)
        frame.addView(dot)
        frame.addView(volIcon)

        val activeOpacity = prefs.getFloat(KEY_ACTIVE_OPACITY, 0.88f)
        frame.alpha = activeOpacity

        return frame
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun setupPillTouchListener(view: View) {
        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var isDragging = false
        var lastTapTime: Long = 0

        view.setOnTouchListener { _, event ->
            val pos = getPillPosition()
            val isNav = isNavBarPosition(pos)

            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    handler.removeCallbacks(idleTimeoutRunnable)
                    undockFromEdge()

                    initialX = pillParams.x
                    initialY = pillParams.y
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
                        pillParams.x = (initialX + dx).toInt()
                        pillParams.y = if (isNav) {
                            // Gravity.BOTTOM: moving finger down decreases bottom margin
                            (initialY - dy).toInt().coerceIn(0, dpToPx(120))
                        } else {
                            (initialY + dy).toInt()
                        }
                        try {
                            windowManager.updateViewLayout(floatingPillView, pillParams)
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
                        val doubleTapEnabled = prefs.getBoolean(KEY_DOUBLE_TAP_LOCK, true)

                        if (doubleTapEnabled && (now - lastTapTime < 320)) {
                            lastTapTime = 0
                            NotificationActionReceiver.triggerHapticFeedback(this)
                            ButtonAccessibilityService.instance?.lockScreen()
                        } else {
                            lastTapTime = now
                            handler.postDelayed({
                                if (lastTapTime == now) {
                                    NotificationActionReceiver.triggerHapticFeedback(this)
                                    toggleActionPanel()
                                }
                            }, 200)
                        }
                    } else if (isDragging) {
                        val swipeVolumeEnabled = prefs.getBoolean(KEY_SWIPE_VOLUME, true)
                        if (swipeVolumeEnabled) {
                            if (!isNav && abs(dx) < 30 && abs(dy) > 60) {
                                adjustVolumeStep(raise = dy < 0)
                            } else if (isNav && abs(dy) < 30 && abs(dx) > 60) {
                                adjustVolumeStep(raise = dx > 0)
                            }
                        }

                        val screenWidth = getScreenWidth()
                        if (isNav) {
                            val pillW = floatingPillView?.width ?: dpToPx(80)
                            val centerX = pillParams.x + pillW / 2f
                            val newPos = when {
                                centerX < screenWidth * 0.34f -> "nav_left"
                                centerX > screenWidth * 0.66f -> "nav_right"
                                else -> "nav_center"
                            }
                            val targetX = when (newPos) {
                                "nav_left" -> dpToPx(14)
                                "nav_center" -> (screenWidth - pillW) / 2
                                else -> screenWidth - pillW - dpToPx(14)
                            }
                            animatePillX(targetX)
                            val bottomDp = (pillParams.y / resources.displayMetrics.density).toInt().coerceIn(0, 64)
                            prefs.edit()
                                .putString(KEY_PILL_POSITION, newPos)
                                .putInt(KEY_NAV_BOTTOM_MARGIN_DP, bottomDp)
                                .apply()
                        } else {
                            val snapToRight = pillParams.x > screenWidth / 2
                            val newPos = if (snapToRight) "right_edge" else "left_edge"
                            snapToEdge(snapToRight)
                            val screenHeight = getScreenHeight().coerceAtLeast(1)
                            val yPct = (pillParams.y.toFloat() / screenHeight).coerceIn(0.08f, 0.85f)
                            prefs.edit()
                                .putString(KEY_PILL_POSITION, newPos)
                                .putInt(KEY_LAST_Y, pillParams.y)
                                .putFloat(KEY_EDGE_Y_PERCENT, yPct)
                                .putBoolean(KEY_IS_ON_RIGHT, snapToRight)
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

    private fun adjustVolumeStep(raise: Boolean) {
        NotificationActionReceiver.triggerHapticFeedback(this)
        audioManager.adjustVolume(
            if (raise) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER,
            AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
        )
    }

    private fun animatePillX(targetX: Int) {
        val animator = ValueAnimator.ofInt(pillParams.x, targetX)
        animator.duration = 180
        animator.addUpdateListener { anim ->
            pillParams.x = anim.animatedValue as Int
            try {
                windowManager.updateViewLayout(floatingPillView, pillParams)
            } catch (_: Exception) {
            }
        }
        animator.start()
    }

    private fun snapToEdge(rightSide: Boolean) {
        val screenWidth = getScreenWidth()
        val pillWidth = floatingPillView?.width ?: dpToPx(38)
        val targetX = if (rightSide) screenWidth - pillWidth else 0
        animatePillX(targetX)
    }

    private fun dockToEdge() {
        if (isExpanded || isDocked || isTemporarilyHidden) return
        val autoDock = prefs.getBoolean(KEY_AUTO_DOCK_IDLE, true)
        if (!autoDock) return

        isDocked = true
        val dockOpacity = prefs.getFloat(KEY_DOCK_OPACITY, 0.28f)
        val pos = getPillPosition()

        if (isNavBarPosition(pos)) {
            floatingPillView?.animate()
                ?.translationY(dpToPx(6).toFloat())
                ?.alpha(dockOpacity)
                ?.setDuration(280)
                ?.start()
        } else {
            val isOnRight = pillParams.x > getScreenWidth() / 2
            val tuckDistance = if (isOnRight) dpToPx(16).toFloat() else -dpToPx(16).toFloat()
            floatingPillView?.animate()
                ?.translationX(tuckDistance)
                ?.alpha(dockOpacity)
                ?.setDuration(280)
                ?.start()
        }
    }

    private fun undockFromEdge() {
        if (!isDocked) return
        isDocked = false
        val activeOpacity = prefs.getFloat(KEY_ACTIVE_OPACITY, 0.88f)

        floatingPillView?.animate()
            ?.translationX(0f)
            ?.translationY(0f)
            ?.alpha(activeOpacity)
            ?.setDuration(150)
            ?.start()
    }

    private fun resetIdleTimer() {
        handler.removeCallbacks(idleTimeoutRunnable)
        undockFromEdge()
        handler.postDelayed(idleTimeoutRunnable, 3500)
    }

    private fun toggleActionPanel() {
        if (isExpanded) {
            collapseActionPanel()
        } else {
            expandActionPanel()
        }
    }

    private fun expandActionPanel() {
        if (isExpanded || isPaymentShieldActive) return
        isExpanded = true
        handler.removeCallbacks(idleTimeoutRunnable)

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val panelParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT
        )

        val panelView = createActionPanelLayout()
        actionPanelOverlayView = panelView

        try {
            windowManager.addView(panelView, panelParams)
        } catch (e: Exception) {
            e.printStackTrace()
            isExpanded = false
        }
    }

    private fun collapseActionPanel() {
        if (!isExpanded) return
        isExpanded = false
        actionPanelOverlayView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
            actionPanelOverlayView = null
        }
        resetIdleTimer()
    }

    private fun createActionPanelLayout(): View {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#44000000"))
            setOnClickListener { collapseActionPanel() }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(20).toFloat()
                setColor(Color.parseColor("#F5111D30"))
                setStroke(dpToPx(1), Color.parseColor("#24344E"))
            }
            setPadding(dpToPx(14), dpToPx(14), dpToPx(14), dpToPx(14))
            elevation = dpToPx(12).toFloat()
            setOnClickListener {}
        }

        val pos = getPillPosition()
        val isNav = isNavBarPosition(pos)
        val screenHeight = getScreenHeight()

        val cardLayoutParams = FrameLayout.LayoutParams(
            dpToPx(280),
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            if (isNav) {
                gravity = when (pos) {
                    "nav_left" -> Gravity.BOTTOM or Gravity.START
                    "nav_center" -> Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
                    else -> Gravity.BOTTOM or Gravity.END
                }
                bottomMargin = dpToPx(prefs.getInt(KEY_NAV_BOTTOM_MARGIN_DP, 10) + 54)
                if (pos == "nav_left") leftMargin = dpToPx(14)
                if (pos == "nav_right") rightMargin = dpToPx(14)
            } else {
                val isOnRight = pos == "right_edge" || pillParams.x > getScreenWidth() / 2
                gravity = if (isOnRight) (Gravity.TOP or Gravity.END) else (Gravity.TOP or Gravity.START)
                topMargin = pillParams.y.coerceIn(dpToPx(40), (screenHeight - dpToPx(390)).coerceAtLeast(dpToPx(60)))
                if (isOnRight) rightMargin = dpToPx(16) else leftMargin = dpToPx(16)
            }
        }
        card.layoutParams = cardLayoutParams

        // Header
        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dpToPx(4), 0, dpToPx(4), dpToPx(10))
        }
        val headerTitle = TextView(this).apply {
            text = "ModeMint Controls"
            textSize = 13f
            setTextColor(Color.parseColor("#9BAAC0"))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f)
        }
        val closeBtn = ImageView(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.parseColor("#9BAAC0"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(18), dpToPx(18))
            setOnClickListener { collapseActionPanel() }
        }
        headerRow.addView(headerTitle)
        headerRow.addView(closeBtn)
        card.addView(headerRow)

        val showLock = prefs.getBoolean(KEY_PAD_SHOW_LOCK, true)
        val showPower = prefs.getBoolean(KEY_PAD_SHOW_POWER, true)
        val showVol = prefs.getBoolean(KEY_PAD_SHOW_VOLUME, true)
        val showShot = prefs.getBoolean(KEY_PAD_SHOW_SCREENSHOT, true)
        val showPaySafe = prefs.getBoolean(KEY_PAD_SHOW_PAYSAFE, true)
        val showHide = prefs.getBoolean(KEY_PAD_SHOW_HIDE, true)

        if (showLock || showPower) {
            val powerRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(0, dpToPx(2), 0, dpToPx(8))
            }
            if (showLock) {
                powerRow.addView(
                    createActionButton(
                        iconRes = R.drawable.ic_lock,
                        label = "Lock Screen",
                        accentColor = Color.parseColor("#35DDAA"),
                        bgColor = Color.parseColor("#18243A")
                    ) {
                        collapseActionPanel()
                        NotificationActionReceiver.triggerHapticFeedback(this)
                        ButtonAccessibilityService.instance?.lockScreen()
                    }
                )
            }
            if (showPower) {
                powerRow.addView(
                    createActionButton(
                        iconRes = R.drawable.ic_power,
                        label = "Power Menu",
                        accentColor = Color.parseColor("#E05260"),
                        bgColor = Color.parseColor("#2A1B2A")
                    ) {
                        collapseActionPanel()
                        NotificationActionReceiver.triggerHapticFeedback(this)
                        ButtonAccessibilityService.instance?.showPowerMenu()
                    }
                )
            }
            card.addView(powerRow)
        }

        if (showVol) {
            val volRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(0, dpToPx(2), 0, dpToPx(8))
            }
            volRow.addView(
                createActionButton(
                    iconRes = R.drawable.ic_vol_down,
                    label = "Vol -",
                    accentColor = Color.parseColor("#20BFC6"),
                    bgColor = Color.parseColor("#18243A")
                ) {
                    adjustVolumeStep(raise = false)
                }
            )
            volRow.addView(
                createActionButton(
                    iconRes = R.drawable.ic_vol_up,
                    label = "Vol +",
                    accentColor = Color.parseColor("#35DDAA"),
                    bgColor = Color.parseColor("#18243A")
                ) {
                    adjustVolumeStep(raise = true)
                }
            )
            volRow.addView(
                createActionButton(
                    iconRes = R.drawable.ic_vol_mute,
                    label = "Mute",
                    accentColor = Color.parseColor("#F59E0B"),
                    bgColor = Color.parseColor("#28231A")
                ) {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    audioManager.adjustVolume(AudioManager.ADJUST_TOGGLE_MUTE, AudioManager.FLAG_SHOW_UI)
                }
            )
            card.addView(volRow)
        }

        if (showShot || showPaySafe || showHide) {
            val utilityRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(0, dpToPx(2), 0, dpToPx(2))
            }
            if (showShot) {
                utilityRow.addView(
                    createActionButton(
                        iconRes = R.drawable.ic_screenshot,
                        label = "Shot",
                        accentColor = Color.parseColor("#35DDAA"),
                        bgColor = Color.parseColor("#152D2C")
                    ) {
                        collapseActionPanel()
                        NotificationActionReceiver.triggerHapticFeedback(this)
                        ButtonAccessibilityService.instance?.takeScreenshot()
                    }
                )
            }
            if (showPaySafe) {
                utilityRow.addView(
                    createActionButton(
                        iconRes = android.R.drawable.ic_lock_idle_lock,
                        label = "Pay Safe",
                        accentColor = Color.parseColor("#20BFC6"),
                        bgColor = Color.parseColor("#142838")
                    ) {
                        collapseActionPanel()
                        pauseForPayment(5)
                    }
                )
            }
            if (showHide) {
                utilityRow.addView(
                    createActionButton(
                        iconRes = android.R.drawable.ic_lock_power_off,
                        label = "Hide 30m",
                        accentColor = Color.parseColor("#9BAAC0"),
                        bgColor = Color.parseColor("#18243A")
                    ) {
                        collapseActionPanel()
                        hideOverlayTemporarily()
                        handler.postDelayed({ restoreOverlay() }, 30 * 60 * 1000L)
                    }
                )
            }
            card.addView(utilityRow)
        }

        root.addView(card)
        return root
    }

    private fun createActionButton(
        iconRes: Int,
        label: String,
        accentColor: Int,
        bgColor: Int,
        onClick: () -> Unit
    ): View {
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f).apply {
                marginEnd = dpToPx(4)
                marginStart = dpToPx(4)
            }
            setPadding(dpToPx(6), dpToPx(10), dpToPx(6), dpToPx(10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(14).toFloat()
                setColor(bgColor)
            }

            val icon = ImageView(context).apply {
                setImageResource(iconRes)
                setColorFilter(accentColor)
                layoutParams = LinearLayout.LayoutParams(dpToPx(22), dpToPx(22))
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
                    topMargin = dpToPx(4)
                }
            }

            addView(icon)
            addView(text)
            setOnClickListener { onClick() }
        }
    }

    private fun getScreenWidth(): Int {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getMetrics(metrics)
        return metrics.widthPixels
    }

    private fun getScreenHeight(): Int {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getMetrics(metrics)
        return metrics.heightPixels
    }

    private fun dpToPx(dp: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    fun updateDimOverlay() {
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(this)
        val enabled = prefs.getBoolean(KEY_EXTRA_DIM_ENABLED, false) &&
            !isPaymentShieldActive &&
            !manualPause

        val opacity = prefs.getFloat(KEY_EXTRA_DIM_OPACITY, 0.35f)
        if (enabled && Settings.canDrawOverlays(this)) {
            val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            }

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
                val view = View(this).apply {
                    setBackgroundColor(Color.BLACK)
                }
                try {
                    windowManager.addView(view, params)
                    dimOverlayView = view
                } catch (_: Exception) {
                }
            } else {
                val params = dimOverlayView?.layoutParams as? WindowManager.LayoutParams
                if (params != null) {
                    params.alpha = opacity.coerceIn(0.05f, 0.75f)
                    try {
                        windowManager.updateViewLayout(dimOverlayView, params)
                    } catch (_: Exception) {
                    }
                }
            }
        } else {
            removeDimOverlayView()
        }
    }

    private fun removePillView() {
        floatingPillView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
            floatingPillView = null
        }
    }

    private fun removeDimOverlayView() {
        dimOverlayView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {
            }
            dimOverlayView = null
        }
    }

    private fun showChargingAlertNotification(levelPct: Int) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val chId = "modemint_charging_alerts"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    chId,
                    "Charging Alerts",
                    NotificationManager.IMPORTANCE_DEFAULT
                )
                nm.createNotificationChannel(channel)
            }
            val notif = NotificationCompat.Builder(this, chId)
                .setSmallIcon(R.drawable.ic_stat_button)
                .setContentTitle("ModeMint • Battery at $levelPct%")
                .setContentText("Your charging target ($levelPct%) has been reached.")
                .setAutoCancel(true)
                .build()
            nm.notify(1003, notif)
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        isServiceRunning = false
        if (instance == this) {
            instance = null
        }
        try {
            unregisterReceiver(batteryReceiver)
        } catch (_: Exception) {
        }
        handler.removeCallbacksAndMessages(null)
        collapseActionPanel()
        removePillView()
        removeDimOverlayView()
        super.onDestroy()
    }
}
