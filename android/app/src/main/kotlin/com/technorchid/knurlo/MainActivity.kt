package com.technorchid.knurlo

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.admin.DevicePolicyManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.os.StatFs
import android.os.SystemClock
import android.provider.DocumentsContract
import android.provider.Settings
import android.util.Base64
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.Calendar
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.minimal.buttonassistant/channel"
    private val REQ_POST_NOTIFICATIONS = 4001
    private val REQ_PICK_WALLPAPER_IMAGES = 5001
    private val REQ_PICK_WALLPAPER_FOLDER = 5002
    private val REQ_PICK_DAY_WALLPAPER = 5003
    private val REQ_EXPORT_BACKUP = 5004
    private val REQ_IMPORT_BACKUP = 5005
    private val bgExecutor = Executors.newSingleThreadExecutor()

    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingWallpaperDay: String = "1"
    private var pendingBackupJson: String = ""

    private var isTorchEnabled = false
    private var appChannel: MethodChannel? = null
    private var pendingOpenTab: Int = -1
    private var sensorManager: SensorManager? = null
    private var accelerometer: Sensor? = null
    private var shakeAction: String = "none" // "none", "torch", "lock"
    private var lastShakeTime: Long = 0
    private var shakeCount: Int = 0

    private val sensorListener = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent?) {
            if (event == null || shakeAction == "none") return
            val x = event.values[0]
            val y = event.values[1]
            val z = event.values[2]
            val gForce = Math.sqrt((x * x + y * y + z * z).toDouble()) / SensorManager.GRAVITY_EARTH
            if (gForce > 2.2) {
                val now = System.currentTimeMillis()
                if (now - lastShakeTime < 700) {
                    shakeCount++
                    if (shakeCount >= 2) {
                        shakeCount = 0
                        lastShakeTime = 0
                        handleShakeTriggered()
                    }
                } else {
                    shakeCount = 1
                    lastShakeTime = now
                }
            }
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingOpenTab = intent?.getIntExtra("open_tab", -1) ?: -1

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val cameraManager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val prefs = getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)

        try {
            sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            accelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            shakeAction = prefs.getString("shake_action", "none") ?: "none"
            updateSensorRegistration()
        } catch (_: Exception) {
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        appChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermissions" -> {
                    val a11yGranted = try {
                        ButtonAccessibilityService.isAccessibilityPermissionGranted(this)
                    } catch (_: Exception) {
                        false
                    }
                    val overlayGranted = try {
                        Settings.canDrawOverlays(this)
                    } catch (_: Exception) {
                        false
                    }
                    val notifGranted = try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
                                PackageManager.PERMISSION_GRANTED &&
                                NotificationManagerCompat.from(this).areNotificationsEnabled()
                        } else {
                            NotificationManagerCompat.from(this).areNotificationsEnabled()
                        }
                    } catch (_: Exception) {
                        false
                    }
                    val usageGranted = try {
                        hasUsageStatsPermission()
                    } catch (_: Exception) {
                        false
                    }
                    val batteryIgnored = try {
                        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            powerManager.isIgnoringBatteryOptimizations(packageName)
                        } else {
                            true
                        }
                    } catch (_: Exception) {
                        false
                    }
                    val dndGranted = try {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            nm.isNotificationPolicyAccessGranted
                        } else {
                            true
                        }
                    } catch (_: Exception) {
                        false
                    }

                    result.success(
                        mapOf(
                            "accessibility" to a11yGranted,
                            "accessibilityRunning" to ButtonAccessibilityService.isRunning(),
                            "overlay" to overlayGranted,
                            "notification" to notifGranted,
                            "usageStats" to usageGranted,
                            "batteryOptimization" to batteryIgnored,
                            "dndAccess" to dndGranted,
                            "serviceRunning" to OverlayController.isOverlayActive(this),
                            "pillSnoozed" to OverlayController.isTemporarilyHiddenNow(),
                            "notificationEnabled" to prefs.getBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, true),
                            "paymentPaused" to AppShieldConfig.isManualPaymentPauseActive(this),
                            "strictLockActive" to AppShieldConfig.isStrictLockActive(this),
                            "deviceAdminActive" to isDeviceAdminActive()
                        )
                    )
                }

                "openAccessibilitySettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "openOverlaySettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        ).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "openNotificationSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_POST_NOTIFICATIONS
                            )
                            result.success(true)
                        } else {
                            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                            } else {
                                Intent("android.settings.APP_NOTIFICATION_SETTINGS").apply {
                                    putExtra("app_package", packageName)
                                    putExtra("app_uid", applicationInfo.uid)
                                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                            }
                            startActivity(intent)
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "openUsageSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "openDndSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "requestBatteryOptimization" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            try {
                                startActivity(intent)
                            } catch (_: Exception) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                        Uri.parse("package:$packageName")
                                    ).apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK }
                                )
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "lockScreen" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val ok = ButtonAccessibilityService.instance?.lockScreen() ?: false
                    result.success(ok)
                }

                "showPowerMenu" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val ok = ButtonAccessibilityService.instance?.showPowerMenu() ?: false
                    result.success(ok)
                }

                "takeScreenshot" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val ok = ButtonAccessibilityService.instance?.takeScreenshot() ?: false
                    result.success(ok)
                }

                "goHome" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    result.success(ButtonAccessibilityService.instance?.goHome() ?: false)
                }

                "performBack" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    result.success(ButtonAccessibilityService.instance?.performBack() ?: false)
                }

                "openRecents" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    result.success(ButtonAccessibilityService.instance?.openRecents() ?: false)
                }

                "openNotifications" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    result.success(ButtonAccessibilityService.instance?.openNotifications() ?: false)
                }

                "openQuickSettings" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    result.success(ButtonAccessibilityService.instance?.openQuickSettings() ?: false)
                }

                "restoreSnoozedPill" -> {
                    OverlayController.restoreFromSnooze(this)
                    result.success(true)
                }

                "volumeUp" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    audioManager.adjustVolume(
                        AudioManager.ADJUST_RAISE,
                        AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                    )
                    result.success(true)
                }

                "volumeDown" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    audioManager.adjustVolume(
                        AudioManager.ADJUST_LOWER,
                        AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                    )
                    result.success(true)
                }

                "volumeMute" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    audioManager.adjustVolume(
                        AudioManager.ADJUST_TOGGLE_MUTE,
                        AudioManager.FLAG_SHOW_UI
                    )
                    result.success(true)
                }

                "openVolumePanel" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                            val panelIntent = Intent(Settings.Panel.ACTION_VOLUME).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(panelIntent)
                        } else {
                            audioManager.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        audioManager.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                        result.success(true)
                    }
                }

                "getVolumeInfo" -> {
                    val streamType = AudioManager.STREAM_MUSIC
                    val current = audioManager.getStreamVolume(streamType)
                    val max = audioManager.getStreamMaxVolume(streamType)
                    val isMuted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        audioManager.isStreamMute(streamType)
                    } else {
                        current == 0
                    }
                    result.success(mapOf("current" to current, "max" to max, "isMuted" to isMuted))
                }

                "setVolume" -> {
                    val volume = call.argument<Int>("volume") ?: 0
                    audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, volume, AudioManager.FLAG_SHOW_UI)
                    result.success(true)
                }

                "setOverlayServiceEnabled" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    prefs.edit().putBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, enable).apply()
                    if (enable) {
                        OverlayController.restoreFromSnooze(this)
                        if (ButtonAccessibilityService.isRunning() || Settings.canDrawOverlays(this)) {
                            FloatingOverlayService.syncState(this)
                            OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } else {
                        FloatingOverlayService.syncState(this)
                        OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                        result.success(true)
                    }
                }

                "setQuickNotificationEnabled" -> {
                    val enable = call.argument<Boolean>("enable") ?: true
                    prefs.edit().putBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, enable).apply()
                    FloatingOverlayService.syncState(this)
                    result.success(true)
                }

                "getQuickNotificationEnabled" -> {
                    result.success(prefs.getBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, true))
                }

                "updateOverlaySettings" -> {
                    val editor = prefs.edit()
                    call.argument<Boolean>("hideInLandscape")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_HIDE_IN_LANDSCAPE, it)
                    }
                    call.argument<Boolean>("autoDockIdle")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_AUTO_DOCK_IDLE, it)
                    }
                    call.argument<Double>("dockOpacity")?.let {
                        editor.putFloat(FloatingOverlayService.KEY_DOCK_OPACITY, it.toFloat())
                    }
                    call.argument<Double>("activeOpacity")?.let {
                        editor.putFloat(FloatingOverlayService.KEY_ACTIVE_OPACITY, it.toFloat())
                    }
                    call.argument<String>("pillSize")?.let {
                        editor.putString(FloatingOverlayService.KEY_PILL_SIZE, it)
                    }
                    call.argument<String>("pillPosition")?.let { pos ->
                        editor.putString(FloatingOverlayService.KEY_PILL_POSITION, pos)
                        if (pos == "left_edge" || pos == "right_edge") {
                            editor.putBoolean(FloatingOverlayService.KEY_IS_ON_RIGHT, pos == "right_edge")
                        }
                    }
                    call.argument<Int>("navBottomMarginDp")?.let {
                        editor.putInt(FloatingOverlayService.KEY_NAV_BOTTOM_MARGIN_DP, it.coerceIn(0, 64))
                    }
                    call.argument<Double>("edgeYPercent")?.let { pct ->
                        val clamped = pct.toFloat().coerceIn(0.08f, 0.85f)
                        editor.putFloat(FloatingOverlayService.KEY_EDGE_Y_PERCENT, clamped)
                        val h = resources.displayMetrics.heightPixels
                        editor.putInt(FloatingOverlayService.KEY_LAST_Y, (h * clamped).toInt())
                    }
                    call.argument<Boolean>("doubleTapLock")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_DOUBLE_TAP_LOCK, it)
                    }
                    call.argument<Boolean>("swipeVolume")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_SWIPE_VOLUME, it)
                    }
                    call.argument<Boolean>("hapticFeedback")?.let {
                        editor.putBoolean("haptic_feedback", it)
                    }
                    call.argument<Boolean>("persistentNotification")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, it)
                    }
                    editor.apply()

                    FloatingOverlayService.syncState(this)
                    OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                    result.success(true)
                }

                "getOverlayNativePosition" -> {
                    val savedPos = prefs.getString(FloatingOverlayService.KEY_PILL_POSITION, null)
                        ?: if (prefs.getBoolean(FloatingOverlayService.KEY_IS_ON_RIGHT, true)) "right_edge" else "left_edge"
                    val navMargin = prefs.getInt(FloatingOverlayService.KEY_NAV_BOTTOM_MARGIN_DP, 10)
                    val edgeY = prefs.getFloat(FloatingOverlayService.KEY_EDGE_Y_PERCENT, 0.36f).toDouble()
                    result.success(
                        mapOf(
                            "pillPosition" to savedPos,
                            "navBottomMarginDp" to navMargin,
                            "edgeYPercent" to edgeY
                        )
                    )
                }

                // --- Payment Shield (PhonePe / Paytm / UPI fix) ---
                "getPaymentShieldConfig" -> {
                    val autoHide = prefs.getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_HIDE, true)
                    val autoPauseA11y = prefs.getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_PAUSE_A11Y, false)
                    val customApps = (prefs.getStringSet(AppShieldConfig.KEY_PAYMENT_CUSTOM_APPS, emptySet()) ?: emptySet()).toList()
                    val pausedUntil = prefs.getLong(AppShieldConfig.KEY_PAYMENT_PAUSED_UNTIL, 0L)
                    val remainingSec = ((pausedUntil - System.currentTimeMillis()) / 1000L).coerceAtLeast(0L).toInt()
                    result.success(
                        mapOf(
                            "autoHideOverlay" to autoHide,
                            "autoPauseAccessibility" to autoPauseA11y,
                            "customPackages" to customApps,
                            "isManualPaused" to (remainingSec > 0),
                            "pausedRemainingSeconds" to remainingSec
                        )
                    )
                }

                "savePaymentShieldConfig" -> {
                    val autoHide = call.argument<Boolean>("autoHideOverlay") ?: true
                    val autoPauseA11y = call.argument<Boolean>("autoPauseAccessibility") ?: false
                    val customApps = call.argument<List<String>>("customPackages")?.toSet() ?: emptySet()
                    prefs.edit()
                        .putBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_HIDE, autoHide)
                        .putBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_PAUSE_A11Y, autoPauseA11y)
                        .putStringSet(AppShieldConfig.KEY_PAYMENT_CUSTOM_APPS, customApps)
                        .apply()
                    result.success(true)
                }

                "pauseForPayment" -> {
                    val minutes = call.argument<Int>("minutes") ?: 5
                    OverlayController.pauseForPayment(this, minutes)
                    result.success(true)
                }

                "resumeFromPayment" -> {
                    OverlayController.resumeFromPayment(this)
                    result.success(true)
                }

                "pauseAccessibilityNow" -> {
                    if (AppShieldConfig.isStrictLockActive(this)) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val service = ButtonAccessibilityService.instance
                    if (service != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        QuickNotificationManager.showReenableAccessibilityNotification(this, "com.phonepe.app")
                        service.disableSelf()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }

                // --- Background Focus / Break Chronometer ---
                "scheduleFocusTimer" -> {
                    val totalSeconds = (call.argument<Int>("totalSeconds") ?: (25 * 60)).coerceAtLeast(1)
                    val remainingSeconds = (call.argument<Int>("remainingSeconds") ?: totalSeconds).coerceAtLeast(1)
                    val isBreak = call.argument<Boolean>("isBreak") ?: false
                    val tag = call.argument<String>("tag") ?: "Deep Work"
                    val restoreRingerMode = call.argument<Int>("restoreRingerMode") ?: -1
                    val endMs = FocusTimerManager.startOrResume(
                        this,
                        totalSeconds,
                        remainingSeconds,
                        isBreak,
                        tag,
                        restoreRingerMode
                    )
                    result.success(endMs)
                }

                "pauseFocusTimer" -> {
                    val remainingSeconds = (call.argument<Int>("remainingSeconds") ?: 0).coerceAtLeast(0)
                    FocusTimerManager.pause(this, remainingSeconds)
                    result.success(true)
                }

                "resetFocusTimer" -> {
                    val totalSeconds = (call.argument<Int>("totalSeconds") ?: (25 * 60)).coerceAtLeast(1)
                    val isBreak = call.argument<Boolean>("isBreak") ?: false
                    val tag = call.argument<String>("tag") ?: "Deep Work"
                    FocusTimerManager.reset(this, totalSeconds, isBreak, tag)
                    result.success(true)
                }

                "getFocusTimerState" -> {
                    result.success(FocusTimerManager.getState(this))
                }

                "ackFocusTimerCompleted" -> {
                    FocusTimerManager.acknowledgeCompleted(this)
                    result.success(true)
                }

                "consumePendingTab" -> {
                    val tab = pendingOpenTab
                    pendingOpenTab = -1
                    result.success(tab)
                }

                // --- Strict Focus Lock & Device Admin Uninstall Protection ---
                "getStrictLockConfig" -> {
                    result.success(buildStrictLockMap())
                }

                "activateStrictLock" -> {
                    val durationMinutes = (call.argument<Int>("durationMinutes") ?: 30).coerceIn(1, 10080)
                    val blockUninstall = call.argument<Boolean>("blockUninstall") ?: true
                    AppShieldConfig.activateStrictLock(this, durationMinutes, blockUninstall)
                    result.success(buildStrictLockMap())
                }

                "isDeviceAdminActive" -> {
                    result.success(isDeviceAdminActive())
                }

                "requestDeviceAdmin" -> {
                    try {
                        val comp = ComponentName(this, AzovynDeviceAdminReceiver::class.java)
                        val intent = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
                            putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, comp)
                            putExtra(
                                DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                                "Prevents Knurlo from being uninstalled while a Strict Focus Lock time period is active."
                            )
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "removeDeviceAdmin" -> {
                    if (AppShieldConfig.isStrictLockActive(this)) {
                        result.success(false)
                    } else {
                        try {
                            val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
                            val comp = ComponentName(this, AzovynDeviceAdminReceiver::class.java)
                            if (dpm.isAdminActive(comp)) {
                                dpm.removeActiveAdmin(comp)
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }

                // --- Installed Apps Picker ---
                "getInstalledApps" -> {
                    val includeIcons = call.argument<Boolean>("includeIcons") ?: false
                    bgExecutor.execute {
                        val apps = try {
                            loadInstalledLaunchableApps(includeIcons)
                        } catch (_: Throwable) {
                            emptyList()
                        }
                        runOnUiThread { result.success(apps) }
                    }
                }

                "getAppIcons" -> {
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    bgExecutor.execute {
                        val icons = loadAppIcons(packages.take(30))
                        runOnUiThread { result.success(icons) }
                    }
                }

                // --- App Blocker ---
                "getAppBlockerConfig" -> {
                    val enabled = prefs.getBoolean(AppShieldConfig.KEY_BLOCKER_ENABLED, false)
                    val strictNow = prefs.getBoolean(AppShieldConfig.KEY_BLOCKER_STRICT_NOW, false)
                    val blocked = (prefs.getStringSet(AppShieldConfig.KEY_BLOCKER_PACKAGES, emptySet()) ?: emptySet()).toList()
                    val schedules = AppShieldConfig.getSchedules(this).map { s ->
                        mapOf(
                            "id" to s.id,
                            "name" to s.name,
                            "startMinutes" to s.startMinutes,
                            "endMinutes" to s.endMinutes,
                            "days" to s.days,
                            "enabled" to s.enabled
                        )
                    }
                    result.success(
                        mapOf(
                            "enabled" to enabled,
                            "strictNow" to strictNow,
                            "blockedPackages" to blocked,
                            "schedules" to schedules
                        )
                    )
                }

                "saveAppBlockerConfig" -> {
                    val locked = AppShieldConfig.isStrictLockActive(this)
                    val existingEnabled = prefs.getBoolean(AppShieldConfig.KEY_BLOCKER_ENABLED, false)
                    val existingStrictNow = prefs.getBoolean(AppShieldConfig.KEY_BLOCKER_STRICT_NOW, false)
                    val existingBlocked = AppShieldConfig.getBlockedPackages(this)

                    val reqEnabled = call.argument<Boolean>("enabled") ?: false
                    val reqStrictNow = call.argument<Boolean>("strictNow") ?: false
                    val reqBlocked = call.argument<List<String>>("blockedPackages")?.toSet() ?: emptySet()
                    val schedulesList = call.argument<List<Map<String, Any>>>("schedules") ?: emptyList()

                    val finalEnabled = if (locked && existingEnabled) true else reqEnabled
                    val finalStrictNow = if (locked && existingStrictNow) true else reqStrictNow
                    val finalBlocked = if (locked) (existingBlocked + reqBlocked) else reqBlocked

                    val jsonArr = JSONArray()
                    for (item in schedulesList) {
                        val obj = JSONObject()
                        obj.put("id", item["id"]?.toString() ?: "")
                        obj.put("name", item["name"]?.toString() ?: "Focus Block")
                        obj.put("startMinutes", (item["startMinutes"] as? Number)?.toInt() ?: (9 * 60))
                        obj.put("endMinutes", (item["endMinutes"] as? Number)?.toInt() ?: (17 * 60))
                        obj.put("enabled", item["enabled"] as? Boolean ?: true)
                        val daysArr = JSONArray()
                        val daysRaw = item["days"] as? List<*> ?: listOf(1, 2, 3, 4, 5, 6, 7)
                        for (d in daysRaw) {
                            (d as? Number)?.let { daysArr.put(it.toInt()) }
                        }
                        obj.put("days", daysArr)
                        jsonArr.put(obj)
                    }

                    val editor = prefs.edit()
                        .putBoolean(AppShieldConfig.KEY_BLOCKER_ENABLED, finalEnabled)
                        .putBoolean(AppShieldConfig.KEY_BLOCKER_STRICT_NOW, finalStrictNow)
                        .putStringSet(AppShieldConfig.KEY_BLOCKER_PACKAGES, finalBlocked)
                    if (!locked || AppShieldConfig.getSchedules(this).isEmpty()) {
                        editor.putString(AppShieldConfig.KEY_BLOCKER_SCHEDULES, jsonArr.toString())
                    }
                    editor.apply()

                    result.success(true)
                }

                // --- Specific Website Blocker ---
                "getWebsiteBlockerConfig" -> {
                    val enabled = prefs.getBoolean(AppShieldConfig.KEY_WEB_BLOCKER_ENABLED, false)
                    val followSchedule = prefs.getBoolean(AppShieldConfig.KEY_WEB_BLOCKER_FOLLOW_SCHEDULE, false)
                    val blockedWebsites = AppShieldConfig.getBlockedWebsites(this).sorted()
                    result.success(
                        mapOf(
                            "enabled" to enabled,
                            "followSchedule" to followSchedule,
                            "blockedWebsites" to blockedWebsites
                        )
                    )
                }

                "saveWebsiteBlockerConfig" -> {
                    val locked = AppShieldConfig.isStrictLockActive(this)
                    val existingEnabled = prefs.getBoolean(AppShieldConfig.KEY_WEB_BLOCKER_ENABLED, false)
                    val existingSites = AppShieldConfig.getBlockedWebsites(this)

                    val reqEnabled = call.argument<Boolean>("enabled") ?: false
                    val reqFollowSchedule = call.argument<Boolean>("followSchedule") ?: false
                    val rawSites = call.argument<List<String>>("blockedWebsites") ?: emptyList()
                    val normalized = rawSites.mapNotNull {
                        val norm = AppShieldConfig.normalizeWebsiteRule(it)
                        if (norm.isNotEmpty()) norm else null
                    }.toSet()

                    val finalEnabled = if (locked && existingEnabled) true else reqEnabled
                    val finalFollow = if (locked && existingEnabled) prefs.getBoolean(AppShieldConfig.KEY_WEB_BLOCKER_FOLLOW_SCHEDULE, false) else reqFollowSchedule
                    val finalSites = if (locked) (existingSites + normalized) else normalized

                    prefs.edit()
                        .putBoolean(AppShieldConfig.KEY_WEB_BLOCKER_ENABLED, finalEnabled)
                        .putBoolean(AppShieldConfig.KEY_WEB_BLOCKER_FOLLOW_SCHEDULE, finalFollow)
                        .putStringSet(AppShieldConfig.KEY_BLOCKED_WEBSITES, finalSites)
                        .apply()

                    result.success(finalSites.sorted())
                }

                // --- All-App Short-Video Blocker & Daily Scroll Limit ---
                "getShortsConfig" -> {
                    AppShieldConfig.ensureShortsDateCurrent(this)
                    result.success(
                        mapOf(
                            "mode" to AppShieldConfig.getShortsMode(this),
                            "dailyLimit" to AppShieldConfig.getShortsDailyLimit(this),
                            "countToday" to AppShieldConfig.getShortsCountToday(this),
                            "youtubeShorts" to prefs.getBoolean(AppShieldConfig.KEY_SHORTS_YOUTUBE, true),
                            "instagramReels" to prefs.getBoolean(AppShieldConfig.KEY_SHORTS_INSTAGRAM, true),
                            "facebookReels" to prefs.getBoolean(AppShieldConfig.KEY_SHORTS_FACEBOOK, true),
                            "snapchatSpotlight" to prefs.getBoolean(AppShieldConfig.KEY_SHORTS_SNAPCHAT, false),
                            "dedicatedShortApps" to prefs.getBoolean(AppShieldConfig.KEY_SHORTS_DEDICATED, true),
                            "customShortApps" to AppShieldConfig.getShortsCustomApps(this).toList()
                        )
                    )
                }

                "saveShortsConfig" -> {
                    val locked = AppShieldConfig.isStrictLockActive(this)
                    val existingMode = AppShieldConfig.getShortsMode(this)
                    val existingLimit = AppShieldConfig.getShortsDailyLimit(this)

                    val reqMode = call.argument<String>("mode") ?: "off"
                    val reqLimit = (call.argument<Int>("dailyLimit") ?: 10).coerceIn(1, 200)
                    val yt = call.argument<Boolean>("youtubeShorts") ?: true
                    val ig = call.argument<Boolean>("instagramReels") ?: true
                    val fb = call.argument<Boolean>("facebookReels") ?: true
                    val snap = call.argument<Boolean>("snapchatSpotlight") ?: false
                    val dedicated = call.argument<Boolean>("dedicatedShortApps") ?: true
                    val customApps = call.argument<List<String>>("customShortApps")?.toSet() ?: emptySet()

                    val finalMode = if (locked && existingMode != "off" && reqMode == "off") existingMode else reqMode
                    val finalLimit = if (locked && existingMode == "limit") minOf(existingLimit, reqLimit) else reqLimit

                    prefs.edit()
                        .putString(AppShieldConfig.KEY_SHORTS_MODE, finalMode)
                        .putInt(AppShieldConfig.KEY_SHORTS_DAILY_LIMIT, finalLimit)
                        .putBoolean(AppShieldConfig.KEY_SHORTS_YOUTUBE, if (locked) (prefs.getBoolean(AppShieldConfig.KEY_SHORTS_YOUTUBE, true) || yt) else yt)
                        .putBoolean(AppShieldConfig.KEY_SHORTS_INSTAGRAM, if (locked) (prefs.getBoolean(AppShieldConfig.KEY_SHORTS_INSTAGRAM, true) || ig) else ig)
                        .putBoolean(AppShieldConfig.KEY_SHORTS_FACEBOOK, if (locked) (prefs.getBoolean(AppShieldConfig.KEY_SHORTS_FACEBOOK, true) || fb) else fb)
                        .putBoolean(AppShieldConfig.KEY_SHORTS_SNAPCHAT, if (locked) (prefs.getBoolean(AppShieldConfig.KEY_SHORTS_SNAPCHAT, false) || snap) else snap)
                        .putBoolean(AppShieldConfig.KEY_SHORTS_DEDICATED, if (locked) (prefs.getBoolean(AppShieldConfig.KEY_SHORTS_DEDICATED, true) || dedicated) else dedicated)
                        .putStringSet(AppShieldConfig.KEY_SHORTS_CUSTOM_APPS, if (locked) (AppShieldConfig.getShortsCustomApps(this) + customApps) else customApps)
                        .apply()
                    result.success(true)
                }

                "resetShortsToday" -> {
                    prefs.edit().putInt(AppShieldConfig.KEY_SHORTS_COUNT_TODAY, 0).apply()
                    result.success(true)
                }

                // --- Auto Wallpaper (Gallery / Folder Shuffle / Day-Wise) ---
                "getWallpaperConfig" -> {
                    bgExecutor.execute {
                        val folderUri = prefs.getString(WallpaperHelper.KEY_WP_FOLDER_URI, "") ?: ""
                        val folderCount = if (folderUri.isNotEmpty()) {
                            WallpaperHelper.scanFolderImages(this, folderUri).size
                        } else {
                            0
                        }
                        val payload = mapOf(
                            "enabled" to prefs.getBoolean(WallpaperHelper.KEY_WP_ENABLED, false),
                            "mode" to (prefs.getString(WallpaperHelper.KEY_WP_MODE, "shuffle") ?: "shuffle"),
                            "source" to (prefs.getString(WallpaperHelper.KEY_WP_SOURCE, "gallery") ?: "gallery"),
                            "target" to (prefs.getString(WallpaperHelper.KEY_WP_TARGET, "both") ?: "both"),
                            "intervalMinutes" to prefs.getInt(WallpaperHelper.KEY_WP_INTERVAL_MINS, 60),
                            "shuffleRandom" to prefs.getBoolean(WallpaperHelper.KEY_WP_SHUFFLE_RANDOM, true),
                            "galleryUris" to WallpaperHelper.getGalleryUris(this),
                            "folderUri" to folderUri,
                            "folderName" to (prefs.getString(WallpaperHelper.KEY_WP_FOLDER_NAME, "") ?: ""),
                            "folderImageCount" to folderCount,
                            "dayUris" to WallpaperHelper.getDayUris(this)
                        )
                        runOnUiThread { result.success(payload) }
                    }
                }

                "saveWallpaperConfig" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val mode = call.argument<String>("mode") ?: "shuffle"
                    val source = call.argument<String>("source") ?: "gallery"
                    val target = call.argument<String>("target") ?: "both"
                    val intervalMinutes = (call.argument<Int>("intervalMinutes") ?: 60).coerceAtLeast(15)
                    val shuffleRandom = call.argument<Boolean>("shuffleRandom") ?: true

                    prefs.edit()
                        .putBoolean(WallpaperHelper.KEY_WP_ENABLED, enabled)
                        .putString(WallpaperHelper.KEY_WP_MODE, mode)
                        .putString(WallpaperHelper.KEY_WP_SOURCE, source)
                        .putString(WallpaperHelper.KEY_WP_TARGET, target)
                        .putInt(WallpaperHelper.KEY_WP_INTERVAL_MINS, intervalMinutes)
                        .putBoolean(WallpaperHelper.KEY_WP_SHUFFLE_RANDOM, shuffleRandom)
                        .apply()

                    WallpaperHelper.scheduleAlarm(this)
                    result.success(true)
                }

                "pickWallpaperImages" -> {
                    pendingPickerResult?.success(null)
                    pendingPickerResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/*"
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_WALLPAPER_IMAGES)
                    } catch (_: Exception) {
                        pendingPickerResult = null
                        result.success(null)
                    }
                }

                "pickWallpaperFolder" -> {
                    pendingPickerResult?.success(null)
                    pendingPickerResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                            )
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_WALLPAPER_FOLDER)
                    } catch (_: Exception) {
                        pendingPickerResult = null
                        result.success(null)
                    }
                }

                "pickDayWallpaper" -> {
                    pendingPickerResult?.success(null)
                    pendingPickerResult = result
                    pendingWallpaperDay = call.argument<String>("day") ?: "1"
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/*"
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_DAY_WALLPAPER)
                    } catch (_: Exception) {
                        pendingPickerResult = null
                        result.success(null)
                    }
                }

                "removeWallpaperImage" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    val updated = WallpaperHelper.getGalleryUris(this).filter { it != uri }
                    WallpaperHelper.saveGalleryUris(this, updated)
                    result.success(updated)
                }

                "clearDayWallpaper" -> {
                    val day = call.argument<String>("day") ?: ""
                    val map = WallpaperHelper.getDayUris(this)
                    map.remove(day)
                    WallpaperHelper.saveDayUris(this, map)
                    result.success(map)
                }

                "applyWallpaperNow" -> {
                    bgExecutor.execute {
                        val ok = WallpaperHelper.applyNextWallpaper(this)
                        runOnUiThread { result.success(ok) }
                    }
                }

                "getWallpaperThumbnails" -> {
                    val uris = call.argument<List<String>>("uris") ?: emptyList()
                    bgExecutor.execute {
                        val map = mutableMapOf<String, String>()
                        for (u in uris.take(14)) {
                            val b64 = WallpaperHelper.getThumbnailBase64(this, u)
                            if (b64.isNotEmpty()) map[u] = b64
                        }
                        runOnUiThread { result.success(map) }
                    }
                }

                // --- Digital Wellbeing & Usage Stats ---
                "getTodayUsageStats" -> {
                    result.success(getTodayAppUsage())
                }

                "getWeeklyUsageStats" -> {
                    bgExecutor.execute {
                        val weekly = getWeeklyUsageSummary()
                        runOnUiThread { result.success(weekly) }
                    }
                }

                "getDeviceUnlockCount" -> {
                    result.success(getTodayUnlocks())
                }

                // --- Customizable Control Pad & Charging Alerts ---
                "getControlPadConfig" -> {
                    result.success(
                        mapOf(
                            "showLock" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_LOCK, true),
                            "showPower" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_POWER, true),
                            "showVolume" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, true),
                            "showScreenshot" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_SCREENSHOT, true),
                            "showPaySafe" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_PAYSAFE, true),
                            "showHide" to prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_HIDE, true)
                        )
                    )
                }

                "saveControlPadConfig" -> {
                    prefs.edit()
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_LOCK, call.argument<Boolean>("showLock") ?: true)
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_POWER, call.argument<Boolean>("showPower") ?: true)
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, call.argument<Boolean>("showVolume") ?: true)
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_SCREENSHOT, call.argument<Boolean>("showScreenshot") ?: true)
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_PAYSAFE, call.argument<Boolean>("showPaySafe") ?: true)
                        .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_HIDE, call.argument<Boolean>("showHide") ?: true)
                        .apply()
                    ContextProfileConfig.syncControlPadToDefaultProfile(this)
                    OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                    result.success(true)
                }

                "getAppDailyLimits" -> {
                    result.success(AppShieldConfig.getAppDailyLimits(this))
                }

                "saveAppDailyLimits" -> {
                    val raw = call.argument<Map<String, Any?>>("limits") ?: emptyMap()
                    val parsed = mutableMapOf<String, Int>()
                    for ((k, v) in raw) {
                        val mins = (v as? Number)?.toInt() ?: 0
                        if (k.isNotBlank() && mins > 0) {
                            parsed[k] = mins
                        }
                    }
                    AppShieldConfig.saveAppDailyLimits(this, parsed)
                    result.success(AppShieldConfig.getAppDailyLimits(this))
                }

                "getTodayPackageUsageMinutes" -> {
                    val pkg = call.argument<String>("packageName") ?: ""
                    result.success(AppShieldConfig.getTodayPackageUsageMinutes(this, pkg))
                }

                "getBatteryAlertsConfig" -> {
                    result.success(
                        mapOf(
                            "lowBatteryEnabled" to prefs.getBoolean(FloatingOverlayService.KEY_BATTERY_LOW_ALERT_ENABLED, false),
                            "overheatEnabled" to prefs.getBoolean(FloatingOverlayService.KEY_BATTERY_OVERHEAT_ALERT_ENABLED, false)
                        )
                    )
                }

                "saveBatteryAlertsConfig" -> {
                    val lowEnabled = call.argument<Boolean>("lowBatteryEnabled") ?: false
                    val overheatEnabled = call.argument<Boolean>("overheatEnabled") ?: false
                    prefs.edit()
                        .putBoolean(FloatingOverlayService.KEY_BATTERY_LOW_ALERT_ENABLED, lowEnabled)
                        .putBoolean(FloatingOverlayService.KEY_BATTERY_OVERHEAT_ALERT_ENABLED, overheatEnabled)
                        .apply()
                    FloatingOverlayService.syncState(this)
                    result.success(true)
                }

                "getChargingAlertConfig" -> {
                    result.success(
                        mapOf(
                            "enabled" to prefs.getBoolean(FloatingOverlayService.KEY_CHARGING_ALERT_ENABLED, false),
                            "targetLevel" to prefs.getInt(FloatingOverlayService.KEY_CHARGING_ALERT_TARGET, 90)
                        )
                    )
                }

                "saveChargingAlertConfig" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val target = (call.argument<Int>("targetLevel") ?: 90).coerceIn(50, 100)
                    prefs.edit()
                        .putBoolean(FloatingOverlayService.KEY_CHARGING_ALERT_ENABLED, enabled)
                        .putInt(FloatingOverlayService.KEY_CHARGING_ALERT_TARGET, target)
                        .apply()
                    FloatingOverlayService.syncState(this)
                    result.success(true)
                }

                // --- Local Backup & Restore via SAF ---
                "exportBackupJson" -> {
                    pendingBackupJson = call.argument<String>("json") ?: "{}"
                    pendingPickerResult?.success(false)
                    pendingPickerResult = result
                    try {
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, "knurlo_backup.json")
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_EXPORT_BACKUP)
                    } catch (_: Exception) {
                        pendingPickerResult = null
                        result.success(false)
                    }
                }

                "importBackupJson" -> {
                    pendingPickerResult?.success(null)
                    pendingPickerResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_IMPORT_BACKUP)
                    } catch (_: Exception) {
                        pendingPickerResult = null
                        result.success(null)
                    }
                }

                // --- Essential Android Utilities ---
                "toggleTorch" -> {
                    val target = call.argument<Boolean>("enable") ?: !OverlayController.isTorchOn()
                    val success = OverlayController.setOverlayTorch(this, target)
                    isTorchEnabled = OverlayController.isTorchOn()
                    result.success(mapOf("success" to success, "isOn" to isTorchEnabled))
                }

                "isTorchOn" -> {
                    result.success(OverlayController.isTorchOn())
                }

                "setKeepScreenOn" -> {
                    val keepOn = call.argument<Boolean>("keepOn") ?: false
                    OverlayController.setManualKeepAwake(this, keepOn)
                    runOnUiThread {
                        if (keepOn) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }

                "getKeepScreenOnState" -> {
                    result.success(OverlayController.isKeepAwakeActive())
                }

                "getRingerMode" -> {
                    result.success(audioManager.ringerMode)
                }

                "setRingerMode" -> {
                    val mode = call.argument<Int>("mode") ?: AudioManager.RINGER_MODE_NORMAL
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    if (mode == AudioManager.RINGER_MODE_SILENT &&
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                        !nm.isNotificationPolicyAccessGranted
                    ) {
                        result.success(false)
                    } else {
                        try {
                            audioManager.ringerMode = mode
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }

                "getBatteryInfo" -> {
                    val ifilter = IntentFilter(Intent.ACTION_BATTERY_CHANGED)
                    val batteryStatus: Intent? = registerReceiver(null, ifilter)
                    val level = batteryStatus?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                    val scale = batteryStatus?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                    val pct = if (level >= 0 && scale > 0) (level * 100 / scale) else 0
                    val status = batteryStatus?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                    val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                        status == BatteryManager.BATTERY_STATUS_FULL
                    val temp = (batteryStatus?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0
                    val voltageMv = batteryStatus?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) ?: 0
                    val plugged = batteryStatus?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
                    val pluggedType = when (plugged) {
                        BatteryManager.BATTERY_PLUGGED_AC -> "AC Fast"
                        BatteryManager.BATTERY_PLUGGED_USB -> "USB"
                        BatteryManager.BATTERY_PLUGGED_WIRELESS -> "Wireless"
                        else -> "On Battery"
                    }
                    val healthInt = batteryStatus?.getIntExtra(BatteryManager.EXTRA_HEALTH, BatteryManager.BATTERY_HEALTH_GOOD)
                        ?: BatteryManager.BATTERY_HEALTH_GOOD
                    val health = when (healthInt) {
                        BatteryManager.BATTERY_HEALTH_GOOD -> "Good"
                        BatteryManager.BATTERY_HEALTH_OVERHEAT -> "Overheating"
                        BatteryManager.BATTERY_HEALTH_DEAD -> "Degraded"
                        BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "Over Voltage"
                        BatteryManager.BATTERY_HEALTH_COLD -> "Cold"
                        else -> "Normal"
                    }

                    result.success(
                        mapOf(
                            "level" to pct,
                            "isCharging" to isCharging,
                            "temperature" to temp,
                            "voltageMv" to voltageMv,
                            "pluggedType" to pluggedType,
                            "health" to health
                        )
                    )
                }

                "getMultiStreamVolumes" -> {
                    val streams = mapOf(
                        "media" to AudioManager.STREAM_MUSIC,
                        "ring" to AudioManager.STREAM_RING,
                        "alarm" to AudioManager.STREAM_ALARM,
                        "notification" to AudioManager.STREAM_NOTIFICATION
                    )
                    val map = mutableMapOf<String, Map<String, Any>>()
                    for ((key, stream) in streams) {
                        val cur = audioManager.getStreamVolume(stream)
                        val max = audioManager.getStreamMaxVolume(stream)
                        val isMuted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            audioManager.isStreamMute(stream)
                        } else {
                            cur == 0
                        }
                        map[key] = mapOf("current" to cur, "max" to max, "isMuted" to isMuted)
                    }
                    result.success(map)
                }

                "setSpecificStreamVolume" -> {
                    val streamKey = call.argument<String>("stream") ?: "media"
                    val volume = call.argument<Int>("volume") ?: 0
                    val streamType = when (streamKey) {
                        "ring" -> AudioManager.STREAM_RING
                        "alarm" -> AudioManager.STREAM_ALARM
                        "notification" -> AudioManager.STREAM_NOTIFICATION
                        else -> AudioManager.STREAM_MUSIC
                    }
                    audioManager.setStreamVolume(streamType, volume, AudioManager.FLAG_SHOW_UI)
                    result.success(true)
                }

                "getSystemDiagnostics" -> {
                    result.success(getSystemDiagnostics())
                }

                "setExtraDim" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    val opacity = (call.argument<Double>("opacity") ?: 0.35).toFloat()
                    val warmthArg = call.argument<Double>("warmth")
                    val editor = prefs.edit()
                        .putBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, enable)
                        .putFloat(FloatingOverlayService.KEY_EXTRA_DIM_OPACITY, opacity)
                    if (warmthArg != null) {
                        editor.putFloat(
                            FloatingOverlayService.KEY_EXTRA_DIM_WARMTH,
                            warmthArg.toFloat().coerceIn(0f, 1f)
                        )
                    }
                    editor.apply()
                    FloatingOverlayService.syncState(this)
                    OverlayController.updateDimOverlay(this)
                    result.success(true)
                }

                "getExtraDimSettings" -> {
                    val enabled = prefs.getBoolean(FloatingOverlayService.KEY_EXTRA_DIM_ENABLED, false)
                    val opacity = prefs.getFloat(FloatingOverlayService.KEY_EXTRA_DIM_OPACITY, 0.35f).toDouble()
                    val warmth = prefs.getFloat(FloatingOverlayService.KEY_EXTRA_DIM_WARMTH, 0.0f).toDouble()
                    result.success(mapOf("enabled" to enabled, "opacity" to opacity, "warmth" to warmth))
                }

                "setShakeAction" -> {
                    val action = call.argument<String>("action") ?: "none"
                    shakeAction = action
                    prefs.edit().putString("shake_action", action).apply()
                    updateSensorRegistration()
                    result.success(true)
                }

                "getShakeAction" -> {
                    result.success(shakeAction)
                }

                // --- Context-Aware Floating Console Profiles ---
                "getAppProfilesConfig" -> {
                    val fgPkg = OverlayController.getCurrentForegroundPackage()
                    val fgRes = if (fgPkg.isNotBlank()) {
                        ContextProfileConfig.resolveForPackage(this, fgPkg)
                    } else {
                        null
                    }
                    result.success(
                        mapOf(
                            "enabled" to ContextProfileConfig.isEnabled(this),
                            "defaultProfile" to ContextProfileConfig.toMap(ContextProfileConfig.getDefaultProfile(this)),
                            "profiles" to ContextProfileConfig.getAllProfiles(this).map { ContextProfileConfig.toMap(it) },
                            "activeForegroundPkg" to fgPkg,
                            "activeProfileSource" to (fgRes?.source ?: "default")
                        )
                    )
                }

                "setContextProfilesEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    ContextProfileConfig.setEnabled(this, enabled)
                    OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                    result.success(true)
                }

                "saveAppProfile" -> {
                    val args = call.arguments as? Map<String, Any?>
                    if (args != null) {
                        val parsed = ContextProfileConfig.fromMap(args)
                        if (parsed.packageName.isNotBlank()) {
                            ContextProfileConfig.saveProfile(this, parsed)
                            OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }

                "deleteAppProfile" -> {
                    val pkg = call.argument<String>("packageName") ?: ""
                    if (pkg.isNotBlank()) {
                        ContextProfileConfig.deleteProfile(this, pkg)
                        OverlayController.refreshOverlaysForCurrentState(this, forceRebuild = true)
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }

                // --- Device Reliability & Self-Check Centre ---
                "getReliabilitySnapshot" -> {
                    val activeMode = call.argument<String>("activeSmartMode")
                    result.success(ReliabilityEngine.getReliabilitySnapshot(this, activeMode))
                }

                "runDiagnosticProbe" -> {
                    val compId = call.argument<String>("componentId") ?: ""
                    result.success(ReliabilityEngine.runDiagnosticProbe(this, compId))
                }

                "openReliabilitySettings" -> {
                    val target = call.argument<String>("target") ?: "app_info"
                    result.success(ReliabilityEngine.openSettingsTarget(this, target))
                }

                "generateDiagnosticReport" -> {
                    val appVer = call.argument<String>("appVersion") ?: "1.0.0"
                    val activeMode = call.argument<String>("activeSmartMode")
                    result.success(ReliabilityEngine.buildSanitizedReportJson(this, appVer, activeMode))
                }

                "clearDiagnosticLogs" -> {
                    ReliabilityEngine.clearLogs(this)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun loadInstalledLaunchableApps(includeIcons: Boolean = false): List<Map<String, Any>> {
        val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(
                launcherIntent,
                PackageManager.ResolveInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(launcherIntent, 0)
        }

        val seen = HashSet<String>()
        val list = mutableListOf<Map<String, Any>>()

        for (ri in resolveInfos) {
            val pkg = ri.activityInfo?.packageName ?: continue
            if (pkg == packageName || !seen.add(pkg)) continue
            if (AppShieldConfig.SYSTEM_SAFE_PACKAGES.contains(pkg)) continue

            val label = try {
                ri.loadLabel(packageManager)?.toString() ?: pkg
            } catch (_: Throwable) {
                pkg
            }
            val isSocial = AppShieldConfig.SOCIAL_PACKAGE_HINTS.contains(pkg) ||
                label.lowercase().let {
                    it.contains("instagram") || it.contains("facebook") || it.contains("youtube") ||
                        it.contains("snapchat") || it.contains("reddit") || it.contains("twitter") ||
                        it.contains("tiktok") || it.contains("threads") || it.contains("moj") ||
                        it.contains("josh") || it.contains("sharechat") || it.contains("whatsapp") ||
                        it.contains("telegram") || it.contains("discord")
                }
            val isPayment = AppShieldConfig.isPaymentApp(this, pkg)

            val iconBase64 = if (includeIcons) {
                try {
                    drawableToBase64(ri.loadIcon(packageManager))
                } catch (_: Throwable) {
                    ""
                }
            } else {
                ""
            }

            list.add(
                mapOf(
                    "packageName" to pkg,
                    "appName" to label,
                    "isSocial" to isSocial,
                    "isPayment" to isPayment,
                    "icon" to iconBase64
                )
            )
        }

        return list.sortedWith(
            compareByDescending<Map<String, Any>> { it["isSocial"] as Boolean }
                .thenBy { (it["appName"] as String).lowercase() }
        )
    }

    private fun loadAppIcons(packages: List<String>): Map<String, String> {
        val result = mutableMapOf<String, String>()
        for (pkg in packages) {
            try {
                val drawable = packageManager.getApplicationIcon(pkg)
                val b64 = drawableToBase64(drawable)
                if (b64.isNotEmpty()) {
                    result[pkg] = b64
                }
            } catch (_: Throwable) {
            }
        }
        return result
    }

    private fun drawableToBase64(drawable: Drawable): String {
        val size = 40
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        return try {
            val canvas = Canvas(bmp)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 80, out)
            Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        } catch (_: Throwable) {
            ""
        } finally {
            bmp.recycle()
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                android.os.Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                android.os.Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun getTodayAppUsage(): List<Map<String, Any>> {
        if (!hasUsageStatsPermission()) return emptyList()

        val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val startTime = calendar.timeInMillis
        val endTime = System.currentTimeMillis()

        val stats = usageStatsManager.queryUsageStats(
            UsageStatsManager.INTERVAL_DAILY,
            startTime,
            endTime
        )

        val aggregated = mutableMapOf<String, Long>()
        for (stat in stats) {
            val time = stat.totalTimeInForeground
            if (time > 60000) {
                aggregated[stat.packageName] = (aggregated[stat.packageName] ?: 0L) + time
            }
        }

        val result = mutableListOf<Map<String, Any>>()
        val sorted = aggregated.toList().sortedByDescending { it.second }.take(8)

        for ((pkg, timeMs) in sorted) {
            val appLabel = try {
                val appInfo = packageManager.getApplicationInfo(pkg, 0)
                packageManager.getApplicationLabel(appInfo).toString()
            } catch (_: Exception) {
                pkg.substringAfterLast('.')
            }
            result.add(
                mapOf(
                    "packageName" to pkg,
                    "appName" to appLabel,
                    "minutes" to (timeMs / 60000L).toInt()
                )
            )
        }
        return result
    }

    private fun getWeeklyUsageSummary(): List<Map<String, Any>> {
        if (!hasUsageStatsPermission()) return emptyList()
        return try {
            val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val dayFormat = java.text.SimpleDateFormat("EEE", java.util.Locale.US)
            val result = mutableListOf<Map<String, Any>>()

            for (daysAgo in 6 downTo 0) {
                val calStart = Calendar.getInstance().apply {
                    add(Calendar.DAY_OF_YEAR, -daysAgo)
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val startMs = calStart.timeInMillis
                val endMs = if (daysAgo == 0) System.currentTimeMillis() else startMs + 86_400_000L - 1L

                var totalMs = computeForegroundMsFromEvents(usageStatsManager, startMs, endMs)
                if (totalMs <= 0L) {
                    val stats = usageStatsManager.queryUsageStats(
                        UsageStatsManager.INTERVAL_DAILY,
                        startMs,
                        endMs
                    )
                    for (st in stats) {
                        if (st.firstTimeStamp >= startMs - 3_600_000L && st.lastTimeUsed >= startMs) {
                            totalMs += st.totalTimeInForeground
                        }
                    }
                }
                result.add(
                    mapOf(
                        "dayShort" to dayFormat.format(calStart.time),
                        "minutes" to (totalMs / 60000L).toInt().coerceIn(0, 1440),
                        "isToday" to (daysAgo == 0)
                    )
                )
            }
            result
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun computeForegroundMsFromEvents(
        usm: UsageStatsManager,
        startMs: Long,
        endMs: Long
    ): Long {
        if (endMs <= startMs) return 0L
        val events = usm.queryEvents(startMs, endMs)
        val event = UsageEvents.Event()
        val openStarts = mutableMapOf<String, Long>()
        var totalMs = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val pkg = event.packageName ?: continue
            val key = "$pkg:${event.className ?: ""}"
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    openStarts[key] = event.timeStamp
                }
                UsageEvents.Event.ACTIVITY_PAUSED,
                UsageEvents.Event.ACTIVITY_STOPPED -> {
                    val started = openStarts.remove(key) ?: openStarts.remove("$pkg:")
                    if (started != null && event.timeStamp > started) {
                        totalMs += (event.timeStamp - started).coerceAtMost(6 * 3_600_000L)
                    }
                }
            }
        }
        for ((_, started) in openStarts) {
            if (endMs > started) {
                totalMs += (endMs - started).coerceAtMost(6 * 3_600_000L)
            }
        }
        return totalMs
    }

    private fun getTodayUnlocks(): Int {
        if (!hasUsageStatsPermission()) return 0

        val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val startTime = calendar.timeInMillis
        val endTime = System.currentTimeMillis()

        return try {
            val events = usageStatsManager.queryEvents(startTime, endTime)
            var keyguardHiddenCount = 0
            var screenInteractiveCount = 0
            val event = UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                if (event.eventType == 18) { // UsageEvents.Event.KEYGUARD_HIDDEN
                    keyguardHiddenCount++
                } else if (event.eventType == 15) { // UsageEvents.Event.SCREEN_INTERACTIVE
                    screenInteractiveCount++
                }
            }
            if (keyguardHiddenCount > 0) keyguardHiddenCount else screenInteractiveCount
        } catch (_: Exception) {
            0
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_WALLPAPER_IMAGES ||
            requestCode == REQ_PICK_WALLPAPER_FOLDER ||
            requestCode == REQ_PICK_DAY_WALLPAPER ||
            requestCode == REQ_EXPORT_BACKUP ||
            requestCode == REQ_IMPORT_BACKUP
        ) {
            val res = pendingPickerResult
            pendingPickerResult = null

            if (resultCode != Activity.RESULT_OK || data == null) {
                res?.success(if (requestCode == REQ_EXPORT_BACKUP) false else null)
                return
            }

            when (requestCode) {
                REQ_EXPORT_BACKUP -> {
                    val uri = data.data
                    if (uri == null) {
                        res?.success(false)
                        return
                    }
                    bgExecutor.execute {
                        val ok = try {
                            contentResolver.openOutputStream(uri)?.use { out ->
                                out.write(pendingBackupJson.toByteArray(Charsets.UTF_8))
                            }
                            true
                        } catch (_: Exception) {
                            false
                        }
                        runOnUiThread { res?.success(ok) }
                    }
                }

                REQ_IMPORT_BACKUP -> {
                    val uri = data.data
                    if (uri == null) {
                        res?.success(null)
                        return
                    }
                    bgExecutor.execute {
                        val text = try {
                            contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
                        } catch (_: Exception) {
                            null
                        }
                        runOnUiThread { res?.success(text) }
                    }
                }
                REQ_PICK_WALLPAPER_IMAGES -> {
                    val picked = mutableListOf<String>()
                    val clip = data.clipData
                    if (clip != null) {
                        for (i in 0 until clip.itemCount) {
                            val uri = clip.getItemAt(i).uri
                            takePersistablePermission(uri)
                            picked.add(uri.toString())
                        }
                    } else {
                        data.data?.let { uri ->
                            takePersistablePermission(uri)
                            picked.add(uri.toString())
                        }
                    }
                    val merged = (WallpaperHelper.getGalleryUris(this) + picked).distinct()
                    WallpaperHelper.saveGalleryUris(this, merged)
                    res?.success(merged)
                }

                REQ_PICK_WALLPAPER_FOLDER -> {
                    val treeUri = data.data
                    if (treeUri == null) {
                        res?.success(null)
                        return
                    }
                    takePersistablePermission(treeUri)
                    val docId = try {
                        DocumentsContract.getTreeDocumentId(treeUri)
                    } catch (_: Exception) {
                        treeUri.lastPathSegment ?: "Selected Folder"
                    }
                    val folderName = docId.substringAfterLast(':').ifBlank { "Selected Folder" }
                    val treeStr = treeUri.toString()

                    val prefs = getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
                    prefs.edit()
                        .putString(WallpaperHelper.KEY_WP_FOLDER_URI, treeStr)
                        .putString(WallpaperHelper.KEY_WP_FOLDER_NAME, folderName)
                        .putString(WallpaperHelper.KEY_WP_SOURCE, "folder")
                        .apply()
                    WallpaperHelper.scheduleAlarm(this)

                    bgExecutor.execute {
                        val count = WallpaperHelper.scanFolderImages(this, treeStr).size
                        runOnUiThread {
                            res?.success(
                                mapOf(
                                    "folderUri" to treeStr,
                                    "folderName" to folderName,
                                    "folderImageCount" to count
                                )
                            )
                        }
                    }
                }

                REQ_PICK_DAY_WALLPAPER -> {
                    val uri = data.data
                    if (uri == null) {
                        res?.success(null)
                        return
                    }
                    takePersistablePermission(uri)
                    val map = WallpaperHelper.getDayUris(this)
                    map[pendingWallpaperDay] = uri.toString()
                    WallpaperHelper.saveDayUris(this, map)
                    res?.success(map)
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun takePersistablePermission(uri: Uri) {
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: Exception) {
        }
    }

    override fun onResume() {
        super.onResume()
        updateSensorRegistration()
    }

    override fun onPause() {
        super.onPause()
        sensorManager?.unregisterListener(sensorListener)
    }

    private fun updateSensorRegistration() {
        sensorManager?.unregisterListener(sensorListener)
        if (shakeAction != "none" && accelerometer != null) {
            sensorManager?.registerListener(
                sensorListener,
                accelerometer,
                SensorManager.SENSOR_DELAY_UI
            )
        }
    }

    private fun handleShakeTriggered() {
        runOnUiThread {
            NotificationActionReceiver.triggerHapticFeedback(this)
            if (shakeAction == "torch") {
                OverlayController.setOverlayTorch(this)
                isTorchEnabled = OverlayController.isTorchOn()
            } else if (shakeAction == "lock") {
                ButtonAccessibilityService.instance?.lockScreen()
            }
        }
    }

    private fun getSystemDiagnostics(): Map<String, Any> {
        val actManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        actManager.getMemoryInfo(memInfo)
        val totalRamMb = (memInfo.totalMem / (1024 * 1024)).toInt()
        val availRamMb = (memInfo.availMem / (1024 * 1024)).toInt()
        val usedRamMb = totalRamMb - availRamMb
        val ramPercent = if (totalRamMb > 0) (usedRamMb * 100 / totalRamMb) else 0

        val statFs = StatFs(Environment.getDataDirectory().path)
        val totalStorageGb = ((statFs.blockCountLong * statFs.blockSizeLong) / (1024.0 * 1024.0 * 1024.0))
        val freeStorageGb = ((statFs.availableBlocksLong * statFs.blockSizeLong) / (1024.0 * 1024.0 * 1024.0))
        val usedStorageGb = totalStorageGb - freeStorageGb
        val storagePercent = if (totalStorageGb > 0) ((usedStorageGb * 100) / totalStorageGb).toInt() else 0

        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val displayMetrics = resources.displayMetrics
        val refreshRate = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display?.mode?.refreshRate?.toInt() ?: 60
            } else {
                @Suppress("DEPRECATION")
                wm.defaultDisplay.refreshRate.toInt()
            }
        } catch (_: Exception) {
            60
        }

        val uptimeMs = SystemClock.elapsedRealtime()
        val uptimeHours = (uptimeMs / (1000 * 60 * 60)).toInt()
        val uptimeMins = ((uptimeMs / (1000 * 60)) % 60).toInt()

        return mapOf(
            "ramTotalMb" to totalRamMb,
            "ramAvailMb" to availRamMb,
            "ramUsedMb" to usedRamMb,
            "ramPercent" to ramPercent,
            "storageTotalGb" to String.format("%.1f", totalStorageGb),
            "storageFreeGb" to String.format("%.1f", freeStorageGb),
            "storageUsedGb" to String.format("%.1f", usedStorageGb),
            "storagePercent" to storagePercent,
            "refreshRate" to refreshRate,
            "screenWidth" to displayMetrics.widthPixels,
            "screenHeight" to displayMetrics.heightPixels,
            "densityDpi" to displayMetrics.densityDpi,
            "model" to Build.MODEL,
            "brand" to Build.BRAND.replaceFirstChar { it.uppercase() },
            "androidVersion" to Build.VERSION.RELEASE,
            "sdkInt" to Build.VERSION.SDK_INT,
            "uptime" to "${uptimeHours}h ${uptimeMins}m"
        )
    }

    private fun isDeviceAdminActive(): Boolean {
        return try {
            val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
            val comp = ComponentName(this, AzovynDeviceAdminReceiver::class.java)
            dpm.isAdminActive(comp)
        } catch (_: Exception) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val tab = intent.getIntExtra("open_tab", -1)
        if (tab >= 0) {
            pendingOpenTab = tab
            try {
                appChannel?.invokeMethod("openTab", tab)
            } catch (_: Exception) {
            }
        }
    }

    private fun buildStrictLockMap(): Map<String, Any> {
        return mapOf(
            "isActive" to AppShieldConfig.isStrictLockActive(this),
            "untilMs" to AppShieldConfig.getStrictLockUntilMs(this),
            "remainingSeconds" to AppShieldConfig.getStrictLockRemainingSeconds(this),
            "blockUninstall" to AppShieldConfig.isStrictBlockUninstallEnabled(this),
            "deviceAdminActive" to isDeviceAdminActive()
        )
    }
}
