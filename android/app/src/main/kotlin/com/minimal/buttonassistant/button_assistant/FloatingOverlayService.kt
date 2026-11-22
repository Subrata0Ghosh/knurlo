package com.minimal.buttonassistant.button_assistant

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.*
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import kotlin.math.abs

/**
 * High-performance, battery-friendly foreground service that displays a minimal
 * floating assistive pill and expanded action controls.
 *
 * Designed with extensive fullscreen safeguards:
 * 1. Landscape / Fullscreen Auto-Hide: Hides automatically during landscape gaming / video playback.
 * 2. Smart Edge Docking: Contracts to an ultra-thin translucent edge sliver when idle.
 * 3. Gesture shortcuts: Swipe up/down for volume, double tap to lock immediately.
 * 4. Draggable with snap-to-edge physics.
 */
class FloatingOverlayService : Service() {

    companion object {
        const val PREFS_NAME = "button_assistant_prefs"
        const val KEY_SERVICE_ENABLED = "service_enabled"
        const val KEY_NOTIFICATION_ENABLED = "notification_enabled"
        const val KEY_HIDE_IN_LANDSCAPE = "hide_in_landscape"
        const val KEY_AUTO_DOCK_IDLE = "auto_dock_idle"
        const val KEY_DOCK_OPACITY = "dock_opacity" // 0.1 to 1.0
        const val KEY_ACTIVE_OPACITY = "active_opacity" // 0.3 to 1.0
        const val KEY_PILL_SIZE = "pill_size" // small, medium, large
        const val KEY_LAST_Y = "last_y_pos"
        const val KEY_IS_ON_RIGHT = "is_on_right"
        const val KEY_DOUBLE_TAP_LOCK = "double_tap_lock"
        const val KEY_SWIPE_VOLUME = "swipe_volume"
        const val KEY_EXTRA_DIM_ENABLED = "extra_dim_enabled"
        const val KEY_EXTRA_DIM_OPACITY = "extra_dim_opacity"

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

    private val idleTimeoutRunnable = Runnable {
        dockToEdge()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isServiceRunning = true
        instance = this
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        // Start foreground with persistent notification
        QuickNotificationManager.createNotificationChannel(this)
        val notification = QuickNotificationManager.buildNotification(this)
        startForeground(QuickNotificationManager.NOTIFICATION_ID, notification)

        initFloatingPill()
        updateDimOverlay()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // If overlay was closed or config updated, re-apply
        if (floatingPillView == null && Settings.canDrawOverlays(this)) {
            initFloatingPill()
        }
        updateDimOverlay()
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
            // Re-adjust pill to remain within new screen bounds
            floatingPillView?.let {
                snapToEdge(pillParams.x > getScreenWidth() / 2)
            }
        }
    }

    private fun hideOverlayTemporarily() {
        isTemporarilyHidden = true
        collapseActionPanel()
        floatingPillView?.visibility = View.GONE
    }

    private fun restoreOverlay() {
        isTemporarilyHidden = false
        floatingPillView?.visibility = View.VISIBLE
        resetIdleTimer()
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun initFloatingPill() {
        if (!Settings.canDrawOverlays(this)) return

        val displayMetrics = resources.displayMetrics
        val screenWidth = displayMetrics.widthPixels
        val screenHeight = displayMetrics.heightPixels

        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val sizePref = prefs.getString(KEY_PILL_SIZE, "medium") ?: "medium"
        val (widthDp, heightDp) = when (sizePref) {
            "small" -> Pair(32, 68)
            "large" -> Pair(44, 92)
            else -> Pair(38, 80)
        }

        pillParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            val savedY = prefs.getInt(KEY_LAST_Y, screenHeight / 3)
            val isOnRight = prefs.getBoolean(KEY_IS_ON_RIGHT, true)
            x = if (isOnRight) screenWidth - dpToPx(widthDp) else 0
            y = savedY
        }

        val pill = createPillView()
        floatingPillView = pill

        setupPillTouchListener(pill)

        try {
            windowManager.addView(pill, pillParams)
            resetIdleTimer()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun createPillView(): View {
        val sizePref = prefs.getString(KEY_PILL_SIZE, "medium") ?: "medium"
        val (widthDp, heightDp) = when (sizePref) {
            "small" -> Pair(32, 68)
            "large" -> Pair(44, 92)
            else -> Pair(38, 80)
        }

        val widthPx = dpToPx(widthDp)
        val heightPx = dpToPx(heightDp)

        val frame = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            layoutParams = ViewGroup.LayoutParams(widthPx, heightPx)
            setPadding(dpToPx(4), dpToPx(6), dpToPx(4), dpToPx(6))
        }

        val bg = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dpToPx(16).toFloat()
            setColor(Color.parseColor("#EE1E293B")) // Sleek slate dark background
            setStroke(dpToPx(1), Color.parseColor("#4464748B"))
        }
        frame.background = bg

        // Power icon on top
        val powerIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_power)
            setColorFilter(Color.parseColor("#F43F5E")) // Red accent
            layoutParams = LinearLayout.LayoutParams(dpToPx(16), dpToPx(16))
        }

        // Center separator dot
        val dot = View(this).apply {
            val dotBg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#94A3B8"))
            }
            background = dotBg
            val dotParams = LinearLayout.LayoutParams(dpToPx(3), dpToPx(3)).apply {
                topMargin = dpToPx(4)
                bottomMargin = dpToPx(4)
            }
            layoutParams = dotParams
        }

        // Vol icon on bottom
        val volIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_vol_up)
            setColorFilter(Color.parseColor("#38BDF8")) // Cyan accent
            layoutParams = LinearLayout.LayoutParams(dpToPx(16), dpToPx(16))
        }

        frame.addView(powerIcon)
        frame.addView(dot)
        frame.addView(volIcon)

        val activeOpacity = prefs.getFloat(KEY_ACTIVE_OPACITY, 0.85f)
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
                        pillParams.y = (initialY + dy).toInt()
                        try {
                            windowManager.updateViewLayout(floatingPillView, pillParams)
                        } catch (_: Exception) {}
                    }
                    true
                }

                MotionEvent.ACTION_UP -> {
                    val dy = event.rawY - initialTouchY
                    val totalMove = abs(event.rawX - initialTouchX) + abs(dy)

                    if (!isDragging && totalMove < 15) {
                        // Tap or Double Tap
                        val now = System.currentTimeMillis()
                        val doubleTapEnabled = prefs.getBoolean(KEY_DOUBLE_TAP_LOCK, true)

                        if (doubleTapEnabled && (now - lastTapTime < 320)) {
                            // Double tap detected: Quick Lock!
                            lastTapTime = 0
                            NotificationActionReceiver.triggerHapticFeedback(this)
                            ButtonAccessibilityService.instance?.lockScreen()
                        } else {
                            lastTapTime = now
                            // Single tap: Toggle Action Panel
                            handler.postDelayed({
                                if (lastTapTime == now) {
                                    NotificationActionReceiver.triggerHapticFeedback(this)
                                    toggleActionPanel()
                                }
                            }, 200)
                        }
                    } else if (isDragging) {
                        // Check for vertical swipe gesture without much horizontal movement
                        val swipeVolumeEnabled = prefs.getBoolean(KEY_SWIPE_VOLUME, true)
                        val dx = abs(event.rawX - initialTouchX)

                        if (swipeVolumeEnabled && dx < 30 && abs(dy) > 60) {
                            if (dy < 0) {
                                // Swiped UP: Volume Up
                                NotificationActionReceiver.triggerHapticFeedback(this)
                                audioManager.adjustVolume(
                                    AudioManager.ADJUST_RAISE,
                                    AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                                )
                            } else {
                                // Swiped DOWN: Volume Down
                                NotificationActionReceiver.triggerHapticFeedback(this)
                                audioManager.adjustVolume(
                                    AudioManager.ADJUST_LOWER,
                                    AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                                )
                            }
                        }

                        // Snap to nearest side (left or right)
                        val screenWidth = getScreenWidth()
                        val snapToRight = pillParams.x > screenWidth / 2
                        snapToEdge(snapToRight)

                        // Save position
                        prefs.edit()
                            .putInt(KEY_LAST_Y, pillParams.y)
                            .putBoolean(KEY_IS_ON_RIGHT, snapToRight)
                            .apply()
                    }

                    resetIdleTimer()
                    true
                }

                else -> false
            }
        }
    }

    private fun snapToEdge(rightSide: Boolean) {
        val screenWidth = getScreenWidth()
        val pillWidth = floatingPillView?.width ?: dpToPx(32)
        val targetX = if (rightSide) screenWidth - pillWidth else 0

        val animator = ValueAnimator.ofInt(pillParams.x, targetX)
        animator.duration = 200
        animator.addUpdateListener { anim ->
            pillParams.x = anim.animatedValue as Int
            try {
                windowManager.updateViewLayout(floatingPillView, pillParams)
            } catch (_: Exception) {}
        }
        animator.start()
    }

    private fun dockToEdge() {
        if (isExpanded || isDocked || isTemporarilyHidden) return
        val autoDock = prefs.getBoolean(KEY_AUTO_DOCK_IDLE, true)
        if (!autoDock) return

        isDocked = true
        val dockOpacity = prefs.getFloat(KEY_DOCK_OPACITY, 0.25f)
        val isOnRight = pillParams.x > getScreenWidth() / 2
        val tuckDistance = if (isOnRight) dpToPx(16).toFloat() else -dpToPx(16).toFloat()

        floatingPillView?.animate()
            ?.translationX(tuckDistance)
            ?.alpha(dockOpacity)
            ?.setDuration(300)
            ?.start()
    }

    private fun undockFromEdge() {
        if (!isDocked) return
        isDocked = false
        val activeOpacity = prefs.getFloat(KEY_ACTIVE_OPACITY, 0.85f)

        floatingPillView?.animate()
            ?.translationX(0f)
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
        if (isExpanded) return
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
            } catch (_: Exception) {}
            actionPanelOverlayView = null
        }
        resetIdleTimer()
    }

    private fun createActionPanelLayout(): View {
        // Full screen root to catch taps outside and dismiss
        val root = android.widget.FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#33000000")) // semi-transparent backdrop
            setOnClickListener {
                collapseActionPanel()
            }
        }

        // Inner Card containing the buttons
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val cardBg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(22).toFloat()
                setColor(Color.parseColor("#F81E293B")) // Material slate dark
                setStroke(dpToPx(1), Color.parseColor("#38475A"))
            }
            background = cardBg
            setPadding(dpToPx(16), dpToPx(16), dpToPx(16), dpToPx(16))
            elevation = dpToPx(12).toFloat()
            setOnClickListener {
                // Prevent tap from passing to root
            }
        }

        val screenWidth = getScreenWidth()
        val isOnRight = pillParams.x > screenWidth / 2

        val cardLayoutParams = android.widget.FrameLayout.LayoutParams(
            dpToPx(270),
            ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            gravity = if (isOnRight) (Gravity.TOP or Gravity.END) else (Gravity.TOP or Gravity.START)
            topMargin = pillParams.y.coerceIn(dpToPx(40), resources.displayMetrics.heightPixels - dpToPx(380))
            if (isOnRight) rightMargin = dpToPx(16) else leftMargin = dpToPx(16)
        }
        card.layoutParams = cardLayoutParams

        // Header
        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dpToPx(4), 0, dpToPx(4), dpToPx(10))
        }
        val headerTitle = TextView(this).apply {
            text = "Controls"
            textSize = 14f
            setTextColor(Color.parseColor("#94A3B8"))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f)
        }
        val closeBtn = ImageView(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.parseColor("#94A3B8"))
            layoutParams = LinearLayout.LayoutParams(dpToPx(18), dpToPx(18))
            setOnClickListener {
                collapseActionPanel()
            }
        }
        headerRow.addView(headerTitle)
        headerRow.addView(closeBtn)
        card.addView(headerRow)

        // Row 1: Power & Lock
        val powerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dpToPx(4), 0, dpToPx(8))
        }
        val lockBtn = createActionButton(
            iconRes = R.drawable.ic_lock,
            label = "Lock Screen",
            accentColor = Color.parseColor("#38BDF8"),
            bgColor = Color.parseColor("#263341")
        ) {
            collapseActionPanel()
            NotificationActionReceiver.triggerHapticFeedback(this)
            ButtonAccessibilityService.instance?.lockScreen()
        }

        val powerMenuBtn = createActionButton(
            iconRes = R.drawable.ic_power,
            label = "Power Menu",
            accentColor = Color.parseColor("#F43F5E"),
            bgColor = Color.parseColor("#362533")
        ) {
            collapseActionPanel()
            NotificationActionReceiver.triggerHapticFeedback(this)
            ButtonAccessibilityService.instance?.showPowerMenu()
        }
        powerRow.addView(lockBtn)
        powerRow.addView(powerMenuBtn)
        card.addView(powerRow)

        // Row 2: Volume Controls
        val volRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dpToPx(4), 0, dpToPx(8))
        }
        val volDownBtn = createActionButton(
            iconRes = R.drawable.ic_vol_down,
            label = "Vol -",
            accentColor = Color.parseColor("#38BDF8"),
            bgColor = Color.parseColor("#263341")
        ) {
            NotificationActionReceiver.triggerHapticFeedback(this)
            audioManager.adjustVolume(
                AudioManager.ADJUST_LOWER,
                AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
            )
        }

        val volUpBtn = createActionButton(
            iconRes = R.drawable.ic_vol_up,
            label = "Vol +",
            accentColor = Color.parseColor("#38BDF8"),
            bgColor = Color.parseColor("#263341")
        ) {
            NotificationActionReceiver.triggerHapticFeedback(this)
            audioManager.adjustVolume(
                AudioManager.ADJUST_RAISE,
                AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
            )
        }

        val muteBtn = createActionButton(
            iconRes = R.drawable.ic_vol_mute,
            label = "Mute",
            accentColor = Color.parseColor("#F59E0B"),
            bgColor = Color.parseColor("#383226")
        ) {
            NotificationActionReceiver.triggerHapticFeedback(this)
            audioManager.adjustVolume(
                AudioManager.ADJUST_TOGGLE_MUTE,
                AudioManager.FLAG_SHOW_UI
            )
        }
        volRow.addView(volDownBtn)
        volRow.addView(volUpBtn)
        volRow.addView(muteBtn)
        card.addView(volRow)

        // Row 3: Screenshot & Snooze for 30 min (ideal for games/videos!)
        val utilityRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dpToPx(4), 0, dpToPx(4))
        }

        val screenshotBtn = createActionButton(
            iconRes = R.drawable.ic_screenshot,
            label = "Screenshot",
            accentColor = Color.parseColor("#10B981"),
            bgColor = Color.parseColor("#213831")
        ) {
            collapseActionPanel()
            NotificationActionReceiver.triggerHapticFeedback(this)
            ButtonAccessibilityService.instance?.takeScreenshot()
        }

        val snoozeBtn = createActionButton(
            iconRes = android.R.drawable.ic_lock_power_off,
            label = "Hide 30 min",
            accentColor = Color.parseColor("#94A3B8"),
            bgColor = Color.parseColor("#242F3D")
        ) {
            collapseActionPanel()
            hideOverlayTemporarily()
            // Auto restore in 30 minutes
            handler.postDelayed({
                restoreOverlay()
            }, 30 * 60 * 1000L)
        }

        utilityRow.addView(screenshotBtn)
        utilityRow.addView(snoozeBtn)
        card.addView(utilityRow)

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
        val button = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            val lp = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0f).apply {
                marginEnd = dpToPx(4)
                marginStart = dpToPx(4)
            }
            layoutParams = lp
            setPadding(dpToPx(8), dpToPx(10), dpToPx(8), dpToPx(10))

            val bg = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dpToPx(14).toFloat()
                setColor(bgColor)
            }
            background = bg

            val icon = ImageView(context).apply {
                setImageResource(iconRes)
                setColorFilter(accentColor)
                layoutParams = LinearLayout.LayoutParams(dpToPx(24), dpToPx(24))
            }

            val text = TextView(context).apply {
                this.text = label
                textSize = 11f
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
                val textLp = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    topMargin = dpToPx(4)
                }
                layoutParams = textLp
            }

            addView(icon)
            addView(text)

            setOnClickListener {
                onClick()
            }
        }
        return button
    }

    private fun getScreenWidth(): Int {
        val metrics = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getMetrics(metrics)
        return metrics.widthPixels
    }

    private fun dpToPx(dp: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            dp.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    fun updateDimOverlay() {
        val enabled = prefs.getBoolean(KEY_EXTRA_DIM_ENABLED, false)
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
                } catch (_: Exception) {}
            } else {
                val params = dimOverlayView?.layoutParams as? WindowManager.LayoutParams
                if (params != null) {
                    params.alpha = opacity.coerceIn(0.05f, 0.75f)
                    try {
                        windowManager.updateViewLayout(dimOverlayView, params)
                    } catch (_: Exception) {}
                }
            }
        } else {
            dimOverlayView?.let {
                try {
                    windowManager.removeView(it)
                } catch (_: Exception) {}
                dimOverlayView = null
            }
        }
    }

    override fun onDestroy() {
        isServiceRunning = false
        if (instance == this) {
            instance = null
        }
        handler.removeCallbacksAndMessages(null)
        collapseActionPanel()
        floatingPillView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {}
            floatingPillView = null
        }
        dimOverlayView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {}
            dimOverlayView = null
        }
        super.onDestroy()
    }
}
