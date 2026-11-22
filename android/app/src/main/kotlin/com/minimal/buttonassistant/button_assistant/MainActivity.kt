package com.minimal.buttonassistant.button_assistant

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.minimal.buttonassistant/channel"
    private var isTorchEnabled = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val cameraManager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val prefs = getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermissions" -> {
                    val a11yGranted = ButtonAccessibilityService.isAccessibilityPermissionGranted(this)
                    val overlayGranted = Settings.canDrawOverlays(this)
                    val notifGranted = NotificationManagerCompat.from(this).areNotificationsEnabled()
                    val usageGranted = hasUsageStatsPermission()
                    val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                    val batteryIgnored = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        powerManager.isIgnoringBatteryOptimizations(packageName)
                    } else {
                        true
                    }

                    result.success(
                        mapOf(
                            "accessibility" to a11yGranted,
                            "overlay" to overlayGranted,
                            "notification" to notifGranted,
                            "usageStats" to usageGranted,
                            "batteryOptimization" to batteryIgnored,
                            "serviceRunning" to FloatingOverlayService.isServiceRunning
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

                "requestBatteryOptimization" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                data = Uri.parse("package:$packageName")
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }

                "lockScreen" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val service = ButtonAccessibilityService.instance
                    if (service != null) {
                        val ok = service.lockScreen()
                        result.success(ok)
                    } else {
                        result.success(false)
                    }
                }

                "showPowerMenu" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val service = ButtonAccessibilityService.instance
                    if (service != null) {
                        val ok = service.showPowerMenu()
                        result.success(ok)
                    } else {
                        result.success(false)
                    }
                }

                "takeScreenshot" -> {
                    NotificationActionReceiver.triggerHapticFeedback(this)
                    val service = ButtonAccessibilityService.instance
                    if (service != null) {
                        val ok = service.takeScreenshot()
                        result.success(ok)
                    } else {
                        result.success(false)
                    }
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
                            audioManager.adjustVolume(
                                AudioManager.ADJUST_SAME,
                                AudioManager.FLAG_SHOW_UI
                            )
                        }
                        result.success(true)
                    } catch (_: Exception) {
                        audioManager.adjustVolume(
                            AudioManager.ADJUST_SAME,
                            AudioManager.FLAG_SHOW_UI
                        )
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
                    result.success(
                        mapOf(
                            "current" to current,
                            "max" to max,
                            "isMuted" to isMuted
                        )
                    )
                }

                "setVolume" -> {
                    val volume = call.argument<Int>("volume") ?: 0
                    audioManager.setStreamVolume(
                        AudioManager.STREAM_MUSIC,
                        volume,
                        AudioManager.FLAG_SHOW_UI
                    )
                    result.success(true)
                }

                "setOverlayServiceEnabled" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    prefs.edit().putBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, enable).apply()
                    if (enable) {
                        if (Settings.canDrawOverlays(this)) {
                            FloatingOverlayService.startService(this)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } else {
                        FloatingOverlayService.stopService(this)
                        result.success(true)
                    }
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
                    call.argument<Boolean>("doubleTapLock")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_DOUBLE_TAP_LOCK, it)
                    }
                    call.argument<Boolean>("swipeVolume")?.let {
                        editor.putBoolean(FloatingOverlayService.KEY_SWIPE_VOLUME, it)
                    }
                    call.argument<Boolean>("hapticFeedback")?.let {
                        editor.putBoolean("haptic_feedback", it)
                    }
                    editor.apply()

                    // If service is running, restart/refresh overlay
                    if (FloatingOverlayService.isServiceRunning) {
                        FloatingOverlayService.startService(this)
                    }
                    result.success(true)
                }

                // --- Regain-Style Digital Wellbeing & Usage Stats ---
                "getTodayUsageStats" -> {
                    val stats = getTodayAppUsage()
                    result.success(stats)
                }

                "getDeviceUnlockCount" -> {
                    val count = getTodayUnlocks()
                    result.success(count)
                }

                // --- Essential Android Utilities ---
                "toggleTorch" -> {
                    val target = call.argument<Boolean>("enable") ?: !isTorchEnabled
                    val success = try {
                        val cameraId = cameraManager.cameraIdList.firstOrNull()
                        if (cameraId != null) {
                            cameraManager.setTorchMode(cameraId, target)
                            isTorchEnabled = target
                            true
                        } else {
                            false
                        }
                    } catch (_: Exception) {
                        false
                    }
                    result.success(mapOf("success" to success, "isOn" to isTorchEnabled))
                }

                "isTorchOn" -> {
                    result.success(isTorchEnabled)
                }

                "setKeepScreenOn" -> {
                    val keepOn = call.argument<Boolean>("keepOn") ?: false
                    runOnUiThread {
                        if (keepOn) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }

                "getRingerMode" -> {
                    result.success(audioManager.ringerMode)
                }

                "setRingerMode" -> {
                    val mode = call.argument<Int>("mode") ?: AudioManager.RINGER_MODE_NORMAL
                    try {
                        audioManager.ringerMode = mode
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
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

                    result.success(
                        mapOf(
                            "level" to pct,
                            "isCharging" to isCharging,
                            "temperature" to temp
                        )
                    )
                }

                else -> result.notImplemented()
            }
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
            if (time > 60000) { // More than 1 minute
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
            var count = 0
            val event = UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                // Event 15 (SCREEN_INTERACTIVE) or 18 (KEYGUARD_HIDDEN)
                if (event.eventType == 18 || event.eventType == 15) {
                    count++
                }
            }
            (count / 2).coerceAtLeast(1)
        } catch (_: Exception) {
            0
        }
    }
}
