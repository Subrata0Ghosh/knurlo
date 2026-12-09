package com.technorchid.knurlo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.widget.Toast

/**
 * Handles action broadcasts from notification controls, widgets, and quick tiles.
 */
class NotificationActionReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_VOL_UP = "com.minimal.buttonassistant.ACTION_VOL_UP"
        const val ACTION_VOL_DOWN = "com.minimal.buttonassistant.ACTION_VOL_DOWN"
        const val ACTION_VOL_MUTE = "com.minimal.buttonassistant.ACTION_VOL_MUTE"
        const val ACTION_LOCK = "com.minimal.buttonassistant.ACTION_LOCK"
        const val ACTION_POWER_MENU = "com.minimal.buttonassistant.ACTION_POWER_MENU"
        const val ACTION_SCREENSHOT = "com.minimal.buttonassistant.ACTION_SCREENSHOT"
        const val ACTION_TOGGLE_OVERLAY = "com.minimal.buttonassistant.ACTION_TOGGLE_OVERLAY"
        const val ACTION_PAUSE_FOR_PAYMENT = "com.minimal.buttonassistant.ACTION_PAUSE_FOR_PAYMENT"
        const val ACTION_RESUME_FROM_PAYMENT = "com.minimal.buttonassistant.ACTION_RESUME_FROM_PAYMENT"
        const val ACTION_FOCUS_PAUSE = "com.minimal.buttonassistant.ACTION_FOCUS_PAUSE"
        const val ACTION_FOCUS_STOP = "com.minimal.buttonassistant.ACTION_FOCUS_STOP"

        fun triggerHapticFeedback(context: Context) {
            val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
            if (!prefs.getBoolean("haptic_feedback", true)) return

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vibratorManager =
                        context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                    vibratorManager?.defaultVibrator?.vibrate(
                        VibrationEffect.createPredefined(VibrationEffect.EFFECT_CLICK)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        vibrator?.vibrate(
                            VibrationEffect.createOneShot(25, VibrationEffect.DEFAULT_AMPLITUDE)
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        vibrator?.vibrate(25)
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val action = intent?.action ?: return

        triggerHapticFeedback(context)

        when (action) {
            ACTION_VOL_UP -> {
                audioManager.adjustVolume(
                    AudioManager.ADJUST_RAISE,
                    AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                )
            }
            ACTION_VOL_DOWN -> {
                audioManager.adjustVolume(
                    AudioManager.ADJUST_LOWER,
                    AudioManager.FLAG_SHOW_UI or AudioManager.FLAG_PLAY_SOUND
                )
            }
            ACTION_VOL_MUTE -> {
                audioManager.adjustVolume(
                    AudioManager.ADJUST_TOGGLE_MUTE,
                    AudioManager.FLAG_SHOW_UI
                )
            }
            ACTION_LOCK -> {
                val service = ButtonAccessibilityService.instance
                if (service != null) {
                    val locked = service.lockScreen()
                    if (!locked && Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
                        Toast.makeText(context, "Lock Screen requires Android 9+", Toast.LENGTH_SHORT).show()
                    }
                } else {
                    Toast.makeText(
                        context,
                        "Please enable Knurlo in Accessibility Settings to lock screen",
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
            ACTION_POWER_MENU -> {
                val service = ButtonAccessibilityService.instance
                if (service != null) {
                    service.showPowerMenu()
                } else {
                    Toast.makeText(
                        context,
                        "Please enable Knurlo in Accessibility Settings for Power Menu",
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
            ACTION_SCREENSHOT -> {
                val service = ButtonAccessibilityService.instance
                if (service != null) {
                    service.takeScreenshot()
                } else {
                    Toast.makeText(
                        context,
                        "Please enable Knurlo in Accessibility Settings for Screenshot",
                        Toast.LENGTH_LONG
                    ).show()
                }
            }
            ACTION_TOGGLE_OVERLAY -> {
                FloatingOverlayService.toggleOverlay(context)
            }
            ACTION_PAUSE_FOR_PAYMENT -> {
                OverlayController.pauseForPayment(context, 5)
                Toast.makeText(
                    context,
                    "Payment Safe Mode: Overlays paused for 5 min",
                    Toast.LENGTH_SHORT
                ).show()
            }
            ACTION_RESUME_FROM_PAYMENT -> {
                OverlayController.resumeFromPayment(context)
                Toast.makeText(context, "Knurlo overlays resumed", Toast.LENGTH_SHORT).show()
            }
            ACTION_FOCUS_PAUSE -> {
                if (FocusTimerManager.pauseFromNotification(context)) {
                    Toast.makeText(context, "Focus timer paused", Toast.LENGTH_SHORT).show()
                }
            }
            ACTION_FOCUS_STOP -> {
                if (FocusTimerManager.stopFromNotification(context)) {
                    Toast.makeText(context, "Focus timer stopped", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }
}
