package com.technorchid.knurlo

import android.Manifest
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject

/**
 * Pure health/error ring-buffer helper + Android reliability diagnostics engine.
 * Strictly local-only: never collects messages, screen content, passwords,
 * payment info, private usage history, or device advertising/hardware IDs.
 */
object ReliabilityEngine {
    const val KEY_LAST_A11Y_CONNECTED_MS = "rel_last_a11y_connected_ms"
    const val KEY_LAST_A11Y_DISCONNECTED_MS = "rel_last_a11y_disconnected_ms"
    const val KEY_LAST_A11Y_EVENT_MS = "rel_last_a11y_event_ms"
    const val KEY_LAST_OVERLAY_ATTACH_MS = "rel_last_overlay_attach_ms"
    const val KEY_LAST_OVERLAY_ERROR = "rel_last_overlay_error"
    const val KEY_LAST_OVERLAY_ERROR_MS = "rel_last_overlay_error_ms"
    const val KEY_WP_LAST_RESULT = "wp_last_result" // "success", "failed", "skipped"
    const val KEY_WP_LAST_ERROR = "wp_last_error"
    const val KEY_WP_NEXT_SCHEDULED_MS = "wp_next_scheduled_ms"
    const val KEY_BOOT_RECOVERY_MS = "rel_last_boot_recovery_ms"
    const val KEY_RECENT_ERRORS_JSON = "rel_recent_errors_json"

    private const val MAX_ERRORS = 25

    fun recordError(context: Context, component: String, message: String) {
        val prefs = AppShieldConfig.prefs(context)
        val arr = try {
            JSONArray(prefs.getString(KEY_RECENT_ERRORS_JSON, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        val list = mutableListOf<JSONObject>()
        list.add(
            JSONObject().apply {
                put("ts", System.currentTimeMillis())
                put("component", component)
                put("message", message.take(240))
            }
        )
        for (i in 0 until arr.length()) {
            if (list.size >= MAX_ERRORS) break
            arr.optJSONObject(i)?.let { list.add(it) }
        }
        val out = JSONArray()
        list.forEach { out.put(it) }
        prefs.edit().putString(KEY_RECENT_ERRORS_JSON, out.toString()).apply()
    }

    fun getRecentErrors(context: Context): List<Map<String, Any>> {
        val raw = AppShieldConfig.prefs(context).getString(KEY_RECENT_ERRORS_JSON, "[]") ?: "[]"
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { idx ->
                val obj = arr.optJSONObject(idx) ?: return@mapNotNull null
                mapOf(
                    "ts" to obj.optLong("ts", 0L),
                    "component" to obj.optString("component", "system"),
                    "message" to obj.optString("message", "")
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun clearLogs(context: Context) {
        AppShieldConfig.prefs(context).edit()
            .remove(KEY_RECENT_ERRORS_JSON)
            .remove(KEY_LAST_OVERLAY_ERROR)
            .remove(KEY_LAST_OVERLAY_ERROR_MS)
            .remove(KEY_WP_LAST_ERROR)
            .apply()
    }

    fun recordA11yConnected(context: Context) {
        AppShieldConfig.prefs(context).edit()
            .putLong(KEY_LAST_A11Y_CONNECTED_MS, System.currentTimeMillis())
            .apply()
    }

    fun recordA11yDisconnected(context: Context) {
        AppShieldConfig.prefs(context).edit()
            .putLong(KEY_LAST_A11Y_DISCONNECTED_MS, System.currentTimeMillis())
            .apply()
    }

    fun touchA11yEvent(context: Context) {
        val prefs = AppShieldConfig.prefs(context)
        val now = System.currentTimeMillis()
        val prev = prefs.getLong(KEY_LAST_A11Y_EVENT_MS, 0L)
        if (now - prev > 15_000L) {
            prefs.edit().putLong(KEY_LAST_A11Y_EVENT_MS, now).apply()
        }
    }

    fun recordOverlayAttached(context: Context) {
        AppShieldConfig.prefs(context).edit()
            .putLong(KEY_LAST_OVERLAY_ATTACH_MS, System.currentTimeMillis())
            .remove(KEY_LAST_OVERLAY_ERROR)
            .apply()
    }

    fun recordOverlayError(context: Context, error: String) {
        AppShieldConfig.prefs(context).edit()
            .putString(KEY_LAST_OVERLAY_ERROR, error.take(240))
            .putLong(KEY_LAST_OVERLAY_ERROR_MS, System.currentTimeMillis())
            .apply()
        recordError(context, "floating_assistant", error)
    }

    fun recordWallpaperRun(context: Context, success: Boolean, reason: String = "") {
        AppShieldConfig.prefs(context).edit().apply {
            putString(KEY_WP_LAST_RESULT, if (success) "success" else "failed")
            if (success) {
                remove(KEY_WP_LAST_ERROR)
            } else {
                putString(KEY_WP_LAST_ERROR, reason.ifBlank { "No readable wallpaper image or permission expired" })
            }
            apply()
        }
        if (!success && reason.isNotBlank()) {
            recordError(context, "wallpaper_automation", reason)
        }
    }

    fun isUsageStatsGranted(context: Context): Boolean {
        return try {
            val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    fun isNotificationGranted(context: Context): Boolean {
        return try {
            val enabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                enabled && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
            } else {
                enabled
            }
        } catch (_: Exception) {
            false
        }
    }

    fun isBatteryOptimizationIgnored(context: Context): Boolean? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                pm.isIgnoringBatteryOptimizations(context.packageName)
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
    }

    fun isDndGranted(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.isNotificationPolicyAccessGranted
            } catch (_: Exception) {
                false
            }
        } else {
            true
        }
    }

    fun isBackgroundRestricted(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val am = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                am.isBackgroundRestricted
            } catch (_: Exception) {
                false
            }
        } else {
            false
        }
    }

    fun hasFlashHardware(context: Context): Boolean {
        return try {
            val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            cm.cameraIdList.any { id ->
                cm.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
            }
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Collects full live verified component diagnostics (never infers "working" from permission alone).
     */
    fun getReliabilitySnapshot(
        context: Context,
        activeSmartMode: String? = null
    ): Map<String, Any> {
        val prefs = AppShieldConfig.prefs(context)
        val a11yGranted = ButtonAccessibilityService.isAccessibilityPermissionGranted(context)
        val a11yRunning = ButtonAccessibilityService.isRunning()
        val overlayGranted = Settings.canDrawOverlays(context)
        val notifGranted = isNotificationGranted(context)
        val usageGranted = isUsageStatsGranted(context)
        val batteryIgnored = isBatteryOptimizationIgnored(context)
        val bgRestricted = isBackgroundRestricted(context)
        val dndGranted = isDndGranted(context)

        val serviceEnabled = prefs.getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)
        val pillAttached = OverlayController.isPillViewAttached()
        val fgPkg = OverlayController.getCurrentForegroundPackage()
        val fgProfile = if (fgPkg.isNotBlank()) ContextProfileConfig.resolveForPackage(context, fgPkg) else null

        val lastOverlayErr = prefs.getString(KEY_LAST_OVERLAY_ERROR, "") ?: ""
        val lastOverlayErrMs = prefs.getLong(KEY_LAST_OVERLAY_ERROR_MS, 0L)
        val lastOverlayOkMs = prefs.getLong(KEY_LAST_OVERLAY_ATTACH_MS, 0L)
        val lastA11yConnMs = prefs.getLong(KEY_LAST_A11Y_CONNECTED_MS, 0L)
        val lastA11yDiscMs = prefs.getLong(KEY_LAST_A11Y_DISCONNECTED_MS, 0L)

        // 1. Floating Assistant status verification (permission != working!)
        val floatingStatus: String
        val floatingGuidance: String
        when {
            !serviceEnabled -> {
                floatingStatus = "disabled"
                floatingGuidance = "Floating Console master switch is OFF in Control Console."
            }
            !overlayGranted && !a11yRunning -> {
                floatingStatus = "permission_required"
                floatingGuidance = "Enable Accessibility Service or Display Over Other Apps so Android permits drawing the floating console."
            }
            fgProfile?.suppressAllOverlays == true -> {
                floatingStatus = "working"
                floatingGuidance = if (fgProfile.source == "payment_shield") {
                    "Intentionally hidden by Payment Shield while banking/payment protection is active."
                } else {
                    "Intentionally suppressed because the current foreground app (${fgProfile.packageName}) is excluded."
                }
            }
            fgProfile?.hideFloatingPill == true -> {
                floatingStatus = "working"
                floatingGuidance = "Intentionally hidden for ${fgProfile.profile.appName} per your Context Profile."
            }
            OverlayController.isTemporarilyHiddenNow() -> {
                floatingStatus = "needs_attention"
                floatingGuidance = "Floating pill is temporarily snoozed for 30 minutes. Tap Restore or toggle Floating Console."
            }
            pillAttached -> {
                floatingStatus = "working"
                floatingGuidance = "Overlay window attached and responding (${OverlayController.getOverlayModeLabel()})."
            }
            else -> {
                floatingStatus = "needs_attention"
                floatingGuidance = if (lastOverlayErr.isNotBlank()) {
                    "Overlay failed to attach: $lastOverlayErr"
                } else {
                    "Service switch is ON, but the overlay view is not currently attached. Tap Reattach or check overlay permission."
                }
            }
        }

        // 2. Accessibility Service
        val a11yStatus = when {
            a11yGranted && a11yRunning -> "working"
            a11yGranted && !a11yRunning -> "needs_attention"
            else -> "permission_required"
        }
        val a11yGuidance = when (a11yStatus) {
            "working" -> "AccessibilityService bound and processing foreground transitions."
            "needs_attention" -> "Accessibility is enabled in Settings, but the service is disconnected or killed by the system. Toggle it off and back on, and disable battery restriction."
            else -> "Enable Knurlo in Android Accessibility Settings to unlock Lock/Power/Screenshot actions, app/site/shorts blocking, and App Profiles."
        }

        // 3. Scheduled Tasks + Wallpaper Automation
        val wpEnabled = prefs.getBoolean(WallpaperHelper.KEY_WP_ENABLED, false)
        val wpNextMs = prefs.getLong(KEY_WP_NEXT_SCHEDULED_MS, 0L)
        val wpLastMs = prefs.getLong(WallpaperHelper.KEY_WP_LAST_APPLIED_MS, 0L)
        val wpLastResult = prefs.getString(KEY_WP_LAST_RESULT, "") ?: ""
        val wpLastError = prefs.getString(KEY_WP_LAST_ERROR, "") ?: ""
        val schedules = AppShieldConfig.getSchedules(context)
        val enabledSchedulesCount = schedules.count { it.enabled }

        val wpStatus = when {
            !wpEnabled -> "disabled"
            wpLastResult == "failed" -> "needs_attention"
            wpLastResult == "success" || wpNextMs > 0L -> "working"
            else -> "unknown"
        }
        val wpGuidance = when {
            !wpEnabled -> "Wallpaper automation is currently turned off."
            wpLastResult == "failed" -> "Last wallpaper change failed: ${wpLastError.ifBlank { "Check image/folder read access" }}."
            wpLastMs > 0L -> "Last wallpaper applied cleanly; next run scheduled."
            else -> "Enabled; awaiting first AlarmManager trigger."
        }

        val schedulerStatus = when {
            !wpEnabled && enabledSchedulesCount == 0 -> "disabled"
            wpEnabled && wpLastResult == "failed" -> "needs_attention"
            bgRestricted || (batteryIgnored == false) -> "needs_attention"
            wpEnabled && wpNextMs > 0L -> "working"
            enabledSchedulesCount > 0 && !a11yRunning -> "permission_required"
            enabledSchedulesCount > 0 && a11yRunning -> "working"
            else -> "unknown"
        }

        // 4. App Blocker + Shorts + Website Blocker + Daily App Limits
        val appBlockerOn = prefs.getBoolean(AppShieldConfig.KEY_BLOCKER_ENABLED, false)
        val webBlockerOn = prefs.getBoolean(AppShieldConfig.KEY_WEB_BLOCKER_ENABLED, false)
        val shortsMode = AppShieldConfig.getShortsMode(context)
        val dailyLimitsCount = AppShieldConfig.getAppDailyLimits(context).size
        val anyBlockerOn = appBlockerOn || webBlockerOn || shortsMode != "off" || dailyLimitsCount > 0
        val blockerStatus = when {
            !anyBlockerOn -> "disabled"
            !a11yGranted -> "permission_required"
            !a11yRunning -> "needs_attention"
            else -> "working"
        }

        val components = listOf(
            mapOf(
                "id" to "floating_assistant",
                "title" to "Floating Assistant",
                "status" to floatingStatus,
                "requiredPermission" to "Accessibility Service or Display Over Other Apps",
                "lastSuccessMs" to lastOverlayOkMs,
                "lastFailure" to lastOverlayErr,
                "lastFailureMs" to lastOverlayErrMs,
                "guidance" to floatingGuidance,
                "settingsAction" to if (!a11yRunning && !overlayGranted) "overlay" else "accessibility",
                "canTest" to true,
                "description" to "Context-aware floating pill, action pad, and cross-app Keep Awake window."
            ),
            mapOf(
                "id" to "accessibility_service",
                "title" to "Accessibility Service",
                "status" to a11yStatus,
                "requiredPermission" to "Android Accessibility Service",
                "lastSuccessMs" to lastA11yConnMs,
                "lastFailure" to if (a11yStatus == "needs_attention") "Service unbound from OS (disconnected)" else "",
                "lastFailureMs" to lastA11yDiscMs,
                "guidance" to a11yGuidance,
                "settingsAction" to "accessibility",
                "canTest" to true,
                "description" to "Detects foreground app package transitions, enforces blockers, and runs Lock/Power/Screenshot."
            ),
            mapOf(
                "id" to "overlay_permission",
                "title" to "Overlay Permission",
                "status" to if (overlayGranted) "working" else "permission_required",
                "requiredPermission" to "SYSTEM_ALERT_WINDOW (Display over apps)",
                "lastSuccessMs" to 0L,
                "lastFailure" to if (!overlayGranted) "Permission revoked or not granted" else "",
                "lastFailureMs" to 0L,
                "guidance" to if (overlayGranted) "System overlay permission granted." else "Required for fallback floating controls and Extra Dim when Accessibility is off.",
                "settingsAction" to "overlay",
                "canTest" to true,
                "description" to "Allows Knurlo to display floating controls and Extra Dim over apps."
            ),
            mapOf(
                "id" to "usage_access",
                "title" to "Usage Access",
                "status" to if (usageGranted) "working" else "permission_required",
                "requiredPermission" to "PACKAGE_USAGE_STATS",
                "lastSuccessMs" to 0L,
                "lastFailure" to if (!usageGranted) "Usage stats permission denied" else "",
                "lastFailureMs" to 0L,
                "guidance" to if (usageGranted) "Usage access active for Digital Wellbeing screen time & unlock stats." else "Enable Usage Access so Wellbeing shows daily/weekly screen time locally.",
                "settingsAction" to "usage",
                "canTest" to true,
                "description" to "Reads local Android screen-time and device unlock telemetry."
            ),
            mapOf(
                "id" to "notification_permission",
                "title" to "Notification Permission",
                "status" to if (notifGranted) "working" else "permission_required",
                "requiredPermission" to "POST_NOTIFICATIONS",
                "lastSuccessMs" to 0L,
                "lastFailure" to if (!notifGranted) "Notifications blocked in Android settings" else "",
                "lastFailureMs" to 0L,
                "guidance" to if (notifGranted) "Allowed for Quick Controls notification & battery target alerts." else "Enable notifications for Quick Controls shade bar and battery target alerts.",
                "settingsAction" to "notifications",
                "canTest" to false,
                "description" to "Hosts Quick Controls notification actions and battery target alerts."
            ),
            mapOf(
                "id" to "battery_restrictions",
                "title" to "Battery & Background",
                "status" to when {
                    batteryIgnored == null -> "not_supported"
                    bgRestricted -> "needs_attention"
                    batteryIgnored == true -> "working"
                    else -> "needs_attention"
                },
                "requiredPermission" to "Ignore Battery Optimizations / Unrestricted background",
                "lastSuccessMs" to 0L,
                "lastFailure" to if (bgRestricted) "Android App Background Restriction active" else "",
                "lastFailureMs" to 0L,
                "guidance" to when {
                    batteryIgnored == null -> "Battery optimization exemptions are not exposed on this Android API level."
                    bgRestricted -> "Background execution is Restricted in App Info -> Battery. Set to Unrestricted so overlays/schedules survive sleep."
                    batteryIgnored -> "Exempt from Android Doze battery optimization."
                    else -> "Android may throttle background schedules or floating services under battery saver. Consider Unrestricted battery mode."
                },
                "settingsAction" to "battery",
                "canTest" to false,
                "description" to "Determines whether Android Doze or OEM killers pause background services."
            ),
            mapOf(
                "id" to "scheduled_tasks",
                "title" to "Scheduled Tasks",
                "status" to schedulerStatus,
                "requiredPermission" to "Battery Unrestricted + AlarmManager",
                "lastSuccessMs" to wpLastMs,
                "lastFailure" to wpLastError,
                "lastFailureMs" to 0L,
                "guidance" to when (schedulerStatus) {
                    "working" -> "Scheduler active ($enabledSchedulesCount blocker schedule(s), wallpaper=${if (wpEnabled) "ON" else "OFF"})."
                    "needs_attention" -> "Scheduled runs may slip due to battery restriction or last wallpaper failure."
                    "permission_required" -> "Scheduled app blocker rules require Accessibility Service."
                    "disabled" -> "No active scheduled tasks."
                    else -> "Schedule execution state could not be verified yet."
                },
                "settingsAction" to "battery",
                "canTest" to false,
                "description" to "AlarmManager wallpaper rotation and time-window app/website blocking."
            ),
            mapOf(
                "id" to "app_blocker",
                "title" to "App & Shorts Blocker",
                "status" to blockerStatus,
                "requiredPermission" to "Accessibility Service",
                "lastSuccessMs" to if (blockerStatus == "working") lastA11yConnMs else 0L,
                "lastFailure" to if (blockerStatus == "needs_attention") "Accessibility disconnected" else "",
                "lastFailureMs" to lastA11yDiscMs,
                "guidance" to when (blockerStatus) {
                    "working" -> "Blocker monitoring active (apps=$appBlockerOn, web=$webBlockerOn, shorts=$shortsMode)."
                    "disabled" -> "App Blocker, Website Blocker, and Short-Video Guard are all OFF."
                    "permission_required" -> "Enable Accessibility Service to enforce blocking rules."
                    else -> "Accessibility enabled in settings but not responding; toggle it off and on."
                },
                "settingsAction" to "accessibility",
                "canTest" to false,
                "description" to "Blocks restricted apps, specific browser domains, and short-video feeds."
            ),
            mapOf(
                "id" to "smart_modes",
                "title" to "Active Smart Modes",
                "status" to if (!activeSmartMode.isNullOrBlank()) "working" else "disabled",
                "requiredPermission" to "Varies by mode (DND / Overlay / Accessibility)",
                "lastSuccessMs" to 0L,
                "lastFailure" to "",
                "lastFailureMs" to 0L,
                "guidance" to if (!activeSmartMode.isNullOrBlank()) "Mode \"$activeSmartMode\" is active with local safe-restore snapshot." else "No Smart Mode is currently active.",
                "settingsAction" to "app_info",
                "canTest" to false,
                "description" to "Coordinates device toggles, blockers, and safe setting restoration."
            ),
            mapOf(
                "id" to "wallpaper_automation",
                "title" to "Wallpaper Automation",
                "status" to wpStatus,
                "requiredPermission" to "SET_WALLPAPER + Persisted media URI permission",
                "lastSuccessMs" to wpLastMs,
                "lastFailure" to wpLastError,
                "lastFailureMs" to 0L,
                "guidance" to wpGuidance,
                "settingsAction" to "app_info",
                "canTest" to true,
                "description" to "Rotates gallery, folder, or weekday wallpapers via inexact AlarmManager."
            )
        )

        val schedulerInfo = mapOf(
            "wallpaperEnabled" to wpEnabled,
            "wallpaperNextScheduledMs" to wpNextMs,
            "wallpaperPreviousRunMs" to wpLastMs,
            "wallpaperLastResult" to wpLastResult.ifBlank { if (wpEnabled) "pending" else "disabled" },
            "wallpaperFailureReason" to wpLastError,
            "blockerSchedulesEnabledCount" to enabledSchedulesCount,
            "blockerSchedulesTotalCount" to schedules.size,
            "blockerPermissionsReady" to (a11yGranted && a11yRunning),
            "lastBootRecoveryMs" to prefs.getLong(KEY_BOOT_RECOVERY_MS, 0L)
        )

        return mapOf(
            "components" to components,
            "scheduler" to schedulerInfo,
            "recentErrors" to getRecentErrors(context),
            "device" to mapOf(
                "manufacturer" to Build.MANUFACTURER,
                "brand" to Build.BRAND,
                "model" to Build.MODEL,
                "androidVersion" to Build.VERSION.RELEASE,
                "sdkInt" to Build.VERSION.SDK_INT,
                "backgroundRestricted" to bgRestricted,
                "dndGranted" to dndGranted,
                "hasFlashHardware" to hasFlashHardware(context),
                "contextProfilesCount" to ContextProfileConfig.getAllProfiles(context).size,
                "contextProfilesEnabled" to ContextProfileConfig.isEnabled(context)
            )
        )
    }

    fun runDiagnosticProbe(context: Context, componentId: String): Map<String, Any> {
        return when (componentId) {
            "floating_assistant" -> {
                OverlayController.refreshOverlaysForCurrentState(context, forceRebuild = true)
                val attached = OverlayController.isPillViewAttached()
                val enabled = AppShieldConfig.prefs(context).getBoolean(FloatingOverlayService.KEY_SERVICE_ENABLED, false)
                mapOf(
                    "ok" to (attached || !enabled),
                    "detail" to when {
                        !enabled -> "Floating Console switch is OFF. Turn it ON to test live attachment."
                        attached -> "Reattached overlay successfully (${OverlayController.getOverlayModeLabel()})."
                        else -> "Could not attach overlay: grant Accessibility Service or Overlay permission."
                    }
                )
            }
            "accessibility_service" -> {
                val granted = ButtonAccessibilityService.isAccessibilityPermissionGranted(context)
                val running = ButtonAccessibilityService.isRunning()
                mapOf(
                    "ok" to (granted && running),
                    "detail" to when {
                        granted && running -> "AccessibilityService live instance verified (${Build.VERSION.SDK_INT >= Build.VERSION_CODES.P} global actions ready)."
                        granted -> "Setting enabled in OS, but instance is currently unbound."
                        else -> "Accessibility permission not enabled."
                    }
                )
            }
            "overlay_permission" -> {
                val ok = Settings.canDrawOverlays(context)
                mapOf(
                    "ok" to ok,
                    "detail" to if (ok) "SYSTEM_ALERT_WINDOW check passed." else "Display over other apps is not granted."
                )
            }
            "usage_access" -> {
                val granted = isUsageStatsGranted(context)
                var queried = false
                if (granted && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                    try {
                        val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
                        val end = System.currentTimeMillis()
                        usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, end - 3600_000L, end)
                        queried = true
                    } catch (_: Exception) {
                    }
                }
                mapOf(
                    "ok" to (granted && queried),
                    "detail" to when {
                        granted && queried -> "UsageStatsManager query succeeded cleanly."
                        granted -> "AppOps allows Usage Access, but UsageStatsManager returned an error."
                        else -> "Usage Access is not granted."
                    }
                )
            }
            "wallpaper_automation" -> {
                val ok = WallpaperHelper.applyNextWallpaper(context)
                mapOf(
                    "ok" to ok,
                    "detail" to if (ok) "Wallpaper applied cleanly during manual probe." else "Could not apply wallpaper: ensure images or folder remain accessible."
                )
            }
            else -> mapOf("ok" to true, "detail" to "No manual probe required.")
        }
    }

    fun openSettingsTarget(context: Context, target: String): Boolean {
        return try {
            val intent = when (target) {
                "battery" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                    }
                }
                "app_info" -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                "notifications" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                    }
                }
                "usage" -> Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                "overlay" -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${context.packageName}"))
                "accessibility" -> Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
            }
            intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK
            context.startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                context.startActivity(fallback)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    fun buildSanitizedReportJson(
        context: Context,
        appVersion: String,
        activeSmartMode: String? = null
    ): String {
        val snap = getReliabilitySnapshot(context, activeSmartMode)
        val root = JSONObject()
        root.put("app", "Knurlo")
        root.put("appVersion", appVersion)
        root.put("generatedAtMs", System.currentTimeMillis())
        root.put("privacyNotice", "Sanitized local diagnostic report. Excludes personal messages, passwords, screen contents, payment details, and private usage history.")

        @Suppress("UNCHECKED_CAST")
        val dev = snap["device"] as? Map<String, Any> ?: emptyMap()
        root.put("device", JSONObject(dev))

        @Suppress("UNCHECKED_CAST")
        val sched = snap["scheduler"] as? Map<String, Any> ?: emptyMap()
        root.put("scheduler", JSONObject(sched))

        val comps = JSONArray()
        @Suppress("UNCHECKED_CAST")
        val compList = snap["components"] as? List<Map<String, Any>> ?: emptyList()
        for (c in compList) {
            comps.put(JSONObject().apply {
                put("id", c["id"])
                put("status", c["status"])
                put("requiredPermission", c["requiredPermission"])
                put("lastSuccessMs", c["lastSuccessMs"])
                put("lastFailure", c["lastFailure"])
            })
        }
        root.put("components", comps)

        val errs = JSONArray()
        for (e in getRecentErrors(context)) {
            errs.put(JSONObject(e))
        }
        root.put("recentErrors", errs)
        return root.toString(2)
    }
}
