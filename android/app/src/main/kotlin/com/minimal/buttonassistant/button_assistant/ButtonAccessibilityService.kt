package com.minimal.buttonassistant.button_assistant

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.accessibility.AccessibilityEvent

/**
 * Core Accessibility Service that provides hardware-level button equivalents:
 * - Lock Screen: Uses GLOBAL_ACTION_LOCK_SCREEN (Android 9+). Preserves biometric unlock!
 * - Power Dialog: Uses GLOBAL_ACTION_POWER_DIALOG. Exactly identical to long-pressing physical power.
 * - Screenshot: Uses GLOBAL_ACTION_TAKE_SCREENSHOT. Replaces Power + Vol Down combo.
 * - Volume Actions: Uses GLOBAL_ACTION_VOLUME_* on Android 14+ or AudioManager fallback.
 */
class ButtonAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "ButtonA11yService"
        
        @Volatile
        var instance: ButtonAccessibilityService? = null
            private set

        fun isRunning(): Boolean = instance != null

        fun isAccessibilityPermissionGranted(context: Context): Boolean {
            val expectedServiceName = "${context.packageName}/${ButtonAccessibilityService::class.java.canonicalName}"
            val enabledServices = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            ) ?: return false

            val colonSplitter = TextUtils.SimpleStringSplitter(':')
            colonSplitter.setString(enabledServices)
            while (colonSplitter.hasNext()) {
                val componentName = colonSplitter.next()
                if (componentName.equals(expectedServiceName, ignoreCase = true) ||
                    componentName.contains(ButtonAccessibilityService::class.java.simpleName)
                ) {
                    return true
                }
            }
            return false
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        Log.d(TAG, "ButtonAccessibilityService connected and ready")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // Can be used to observe window state or full-screen transitions
    }

    override fun onInterrupt() {
        Log.w(TAG, "ButtonAccessibilityService interrupted")
    }

    override fun onDestroy() {
        if (instance == this) {
            instance = null
        }
        super.onDestroy()
        Log.d(TAG, "ButtonAccessibilityService destroyed")
    }

    /**
     * Locks the screen cleanly without breaking biometric authentication.
     */
    fun lockScreen(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
        } else {
            false
        }
    }

    /**
     * Opens the native Power / Restart / Emergency menu.
     */
    fun showPowerMenu(): Boolean {
        return performGlobalAction(GLOBAL_ACTION_POWER_DIALOG)
    }

    /**
     * Captures a screenshot (virtual replacement for Power + Volume Down).
     */
    fun takeScreenshot(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            performGlobalAction(GLOBAL_ACTION_TAKE_SCREENSHOT)
        } else {
            false
        }
    }

    /**
     * Global volume up via accessibility (Android 14+)
     */
    fun volumeUp(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(16) // GLOBAL_ACTION_VOLUME_UP (API 34)
        } else {
            false
        }
    }

    /**
     * Global volume down via accessibility (Android 14+)
     */
    fun volumeDown(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(17) // GLOBAL_ACTION_VOLUME_DOWN (API 34)
        } else {
            false
        }
    }

    /**
     * Global volume mute via accessibility (Android 14+)
     */
    fun volumeMute(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(18) // GLOBAL_ACTION_VOLUME_MUTE (API 34)
        } else {
            false
        }
    }
}
