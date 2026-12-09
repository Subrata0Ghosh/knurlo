package com.technorchid.knurlo

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build

/**
 * Persists active Focus / Break countdown state across backgrounding, screen sleep,
 * process death, and device reboots, using wall-clock end timestamps and AlarmManager
 * completion alerts without requiring intrusive exact-alarm permissions.
 */
object FocusTimerManager {

    private const val KEY_RUNNING = "focus_timer_running"
    private const val KEY_END_MS = "focus_timer_end_ms"
    private const val KEY_TOTAL_SEC = "focus_timer_total_sec"
    private const val KEY_PAUSED_REM_SEC = "focus_timer_paused_rem_sec"
    private const val KEY_IS_BREAK = "focus_timer_is_break"
    private const val KEY_TAG = "focus_timer_tag"
    private const val KEY_DND_RESTORE_MODE = "focus_timer_dnd_restore_mode"

    private const val KEY_COMPLETED_PENDING = "focus_timer_completed_pending"
    private const val KEY_COMPLETED_MINS = "focus_timer_completed_mins"
    private const val KEY_COMPLETED_WAS_BREAK = "focus_timer_completed_was_break"
    private const val KEY_COMPLETED_TAG = "focus_timer_completed_tag"
    private const val KEY_COMPLETED_AT_MS = "focus_timer_completed_at_ms"

    private const val ALARM_REQUEST_CODE = 4201
    private const val ACTION_COMPLETE = "com.technorchid.knurlo.ACTION_FOCUS_TIMER_COMPLETE"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(
            FloatingOverlayService.PREFS_NAME,
            Context.MODE_PRIVATE
        )

    private fun alarmPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context.applicationContext, FocusTimerReceiver::class.java).apply {
            action = ACTION_COMPLETE
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(context.applicationContext, ALARM_REQUEST_CODE, intent, flags)
    }

    fun startOrResume(
        context: Context,
        totalSeconds: Int,
        remainingSeconds: Int,
        isBreak: Boolean,
        tag: String,
        restoreRingerMode: Int = -1
    ): Long {
        val appCtx = context.applicationContext
        val safeTotal = totalSeconds.coerceAtLeast(1)
        val safeRem = remainingSeconds.coerceAtLeast(1)
        val endMs = System.currentTimeMillis() + safeRem * 1000L

        prefs(appCtx).edit()
            .putBoolean(KEY_RUNNING, true)
            .putLong(KEY_END_MS, endMs)
            .putInt(KEY_TOTAL_SEC, safeTotal)
            .putInt(KEY_PAUSED_REM_SEC, 0)
            .putBoolean(KEY_IS_BREAK, isBreak)
            .putString(KEY_TAG, tag)
            .putInt(KEY_DND_RESTORE_MODE, restoreRingerMode)
            .putBoolean(KEY_COMPLETED_PENDING, false)
            .apply()

        scheduleAlarm(appCtx, endMs)
        FloatingOverlayService.instance?.scheduleFocusCompletionCheck(endMs)
        QuickNotificationManager.cancelFocusCompletedNotification(appCtx)
        QuickNotificationManager.showFocusRunningNotification(appCtx, endMs, isBreak, tag)
        return endMs
    }

    fun syncServiceCheck(service: FloatingOverlayService) {
        val nextDelay = tickServiceCheck(service)
        if (nextDelay > 0L) {
            service.scheduleFocusCompletionCheck(System.currentTimeMillis() + nextDelay)
        }
    }

    /**
     * Checks wall-clock time; triggers completion immediately if due, or returns ms
     * until next check (0 if no active focus timer).
     */
    fun tickServiceCheck(context: Context): Long {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        if (!p.getBoolean(KEY_RUNNING, false)) return 0L
        val endMs = p.getLong(KEY_END_MS, 0L)
        if (endMs <= 0L) return 0L
        val remaining = endMs - System.currentTimeMillis()
        if (remaining <= 0L) {
            onAlarmFired(appCtx, postNotification = true)
            return 0L
        }
        return remaining.coerceAtMost(1000L)
    }

    fun pause(context: Context, remainingSeconds: Int) {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        val safeRem = remainingSeconds.coerceAtLeast(0)
        val restoreMode = p.getInt(KEY_DND_RESTORE_MODE, -1)
        cancelAlarm(appCtx)
        FloatingOverlayService.instance?.cancelFocusCompletionCheck()
        QuickNotificationManager.cancelFocusRunningNotification(appCtx)
        restoreRingerIfNeeded(appCtx, restoreMode)
        p.edit()
            .putBoolean(KEY_RUNNING, false)
            .putLong(KEY_END_MS, 0L)
            .putInt(KEY_PAUSED_REM_SEC, safeRem)
            .putInt(KEY_DND_RESTORE_MODE, -1)
            .apply()
    }

    fun pauseFromNotification(context: Context): Boolean {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        if (!p.getBoolean(KEY_RUNNING, false)) return false
        val endMs = p.getLong(KEY_END_MS, 0L)
        val rem = if (endMs > 0L) {
            ((endMs - System.currentTimeMillis() + 999L) / 1000L).toInt().coerceAtLeast(0)
        } else {
            p.getInt(KEY_PAUSED_REM_SEC, 0)
        }
        pause(appCtx, rem)
        return true
    }

    fun stopFromNotification(context: Context): Boolean {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        val totalSec = p.getInt(KEY_TOTAL_SEC, 25 * 60)
        val isBreak = p.getBoolean(KEY_IS_BREAK, false)
        val tag = p.getString(KEY_TAG, "Deep Work") ?: "Deep Work"
        reset(appCtx, totalSec, isBreak, tag)
        return true
    }

    fun reset(context: Context, totalSeconds: Int, isBreak: Boolean, tag: String) {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        val restoreMode = p.getInt(KEY_DND_RESTORE_MODE, -1)
        cancelAlarm(appCtx)
        FloatingOverlayService.instance?.cancelFocusCompletionCheck()
        QuickNotificationManager.cancelFocusRunningNotification(appCtx)
        QuickNotificationManager.cancelFocusCompletedNotification(appCtx)
        restoreRingerIfNeeded(appCtx, restoreMode)
        p.edit()
            .putBoolean(KEY_RUNNING, false)
            .putLong(KEY_END_MS, 0L)
            .putInt(KEY_TOTAL_SEC, totalSeconds.coerceAtLeast(1))
            .putInt(KEY_PAUSED_REM_SEC, 0)
            .putBoolean(KEY_IS_BREAK, isBreak)
            .putString(KEY_TAG, tag)
            .putInt(KEY_DND_RESTORE_MODE, -1)
            .putBoolean(KEY_COMPLETED_PENDING, false)
            .apply()
    }

    fun onAlarmFired(context: Context, postNotification: Boolean = true) {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        if (!p.getBoolean(KEY_RUNNING, false)) return

        val endMs = p.getLong(KEY_END_MS, 0L)
        val now = System.currentTimeMillis()
        if (endMs > now + 1500L) {
            scheduleAlarm(appCtx, endMs)
            return
        }

        val totalSec = p.getInt(KEY_TOTAL_SEC, 25 * 60)
        val isBreak = p.getBoolean(KEY_IS_BREAK, false)
        val tag = p.getString(KEY_TAG, "Deep Work") ?: "Deep Work"
        val restoreMode = p.getInt(KEY_DND_RESTORE_MODE, -1)
        val completedMins = (totalSec / 60).coerceAtLeast(1)

        p.edit()
            .putBoolean(KEY_RUNNING, false)
            .putLong(KEY_END_MS, 0L)
            .putInt(KEY_PAUSED_REM_SEC, 0)
            .putInt(KEY_DND_RESTORE_MODE, -1)
            .putBoolean(KEY_COMPLETED_PENDING, true)
            .putInt(KEY_COMPLETED_MINS, completedMins)
            .putBoolean(KEY_COMPLETED_WAS_BREAK, isBreak)
            .putString(KEY_COMPLETED_TAG, tag)
            .putLong(KEY_COMPLETED_AT_MS, if (endMs > 0L) endMs else now)
            .apply()

        cancelAlarm(appCtx)
        FloatingOverlayService.instance?.cancelFocusCompletionCheck()
        QuickNotificationManager.cancelFocusRunningNotification(appCtx)
        restoreRingerIfNeeded(appCtx, restoreMode)

        if (postNotification) {
            QuickNotificationManager.showFocusCompletedNotification(appCtx, completedMins, isBreak, tag)
        }
    }

    fun getState(context: Context): Map<String, Any> {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        val running = p.getBoolean(KEY_RUNNING, false)
        val endMs = p.getLong(KEY_END_MS, 0L)
        val now = System.currentTimeMillis()

        if (running && endMs > 0L && now >= endMs) {
            // Finished while UI was asleep or right as user returned
            onAlarmFired(appCtx, postNotification = false)
        }

        val isRunningNow = p.getBoolean(KEY_RUNNING, false)
        val currentEndMs = p.getLong(KEY_END_MS, 0L)
        val totalSec = p.getInt(KEY_TOTAL_SEC, 25 * 60)
        val pausedRemSec = p.getInt(KEY_PAUSED_REM_SEC, 0)
        val remainingSec = if (isRunningNow && currentEndMs > 0L) {
            ((currentEndMs - System.currentTimeMillis() + 999L) / 1000L).toInt().coerceAtLeast(0)
        } else {
            pausedRemSec
        }

        return mapOf(
            "isRunning" to isRunningNow,
            "endMs" to currentEndMs,
            "totalSeconds" to totalSec,
            "remainingSeconds" to remainingSec,
            "pausedRemainingSeconds" to pausedRemSec,
            "isBreak" to p.getBoolean(KEY_IS_BREAK, false),
            "tag" to (p.getString(KEY_TAG, "Deep Work") ?: "Deep Work"),
            "completedPending" to p.getBoolean(KEY_COMPLETED_PENDING, false),
            "completedMinutes" to p.getInt(KEY_COMPLETED_MINS, totalSec / 60),
            "completedWasBreak" to p.getBoolean(KEY_COMPLETED_WAS_BREAK, false),
            "completedTag" to (p.getString(KEY_COMPLETED_TAG, "Deep Work") ?: "Deep Work"),
            "completedAtMs" to p.getLong(KEY_COMPLETED_AT_MS, 0L)
        )
    }

    fun acknowledgeCompleted(context: Context) {
        val appCtx = context.applicationContext
        QuickNotificationManager.cancelFocusCompletedNotification(appCtx)
        prefs(appCtx).edit()
            .putBoolean(KEY_COMPLETED_PENDING, false)
            .apply()
    }

    fun rescheduleOnBoot(context: Context) {
        val appCtx = context.applicationContext
        val p = prefs(appCtx)
        if (!p.getBoolean(KEY_RUNNING, false)) return

        val endMs = p.getLong(KEY_END_MS, 0L)
        if (endMs <= System.currentTimeMillis()) {
            onAlarmFired(appCtx, postNotification = true)
        } else {
            val isBreak = p.getBoolean(KEY_IS_BREAK, false)
            val tag = p.getString(KEY_TAG, "Deep Work") ?: "Deep Work"
            scheduleAlarm(appCtx, endMs)
            QuickNotificationManager.showFocusRunningNotification(appCtx, endMs, isBreak, tag)
        }
    }

    private fun scheduleAlarm(context: Context, triggerAtMs: Long) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = alarmPendingIntent(context)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (am.canScheduleExactAlarms()) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                }
            } else {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
            }
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
        }
    }

    private fun cancelAlarm(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(alarmPendingIntent(context))
    }

    private fun restoreRingerIfNeeded(context: Context, restoreMode: Int) {
        if (restoreMode < 0) return
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !nm.isNotificationPolicyAccessGranted) {
                return
            }
            val am = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            am.ringerMode = restoreMode
        } catch (_: Exception) {
        }
    }
}
