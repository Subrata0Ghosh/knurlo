package com.minimal.buttonassistant.button_assistant

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.minimal.buttonassistant/channel"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val prefs = getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermissions" -> {
                    val a11yGranted = ButtonAccessibilityService.isAccessibilityPermissionGranted(this)
                    val overlayGranted = Settings.canDrawOverlays(this)
                    val notifGranted = NotificationManagerCompat.from(this).areNotificationsEnabled()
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
                    } catch (e: Exception) {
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

                else -> result.notImplemented()
            }
        }
    }
}
