package com.technorchid.knurlo

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat

/**
 * Manages the persistent notification with instant action buttons and
 * payment-mode notifications (including 1-tap Accessibility re-enable prompt).
 */
object QuickNotificationManager {

    const val CHANNEL_ID = "button_assistant_controls_channel"
    const val PAYMENT_CHANNEL_ID = "button_assistant_payment_channel"
    const val FOCUS_ONGOING_CHANNEL_ID = "knurlo_focus_ongoing_channel"
    const val FOCUS_ALERT_CHANNEL_ID = "knurlo_focus_alert_channel"
    const val NOTIFICATION_ID = 1001
    const val REENABLE_A11Y_NOTIFICATION_ID = 1002
    const val FOCUS_ONGOING_NOTIFICATION_ID = 1003
    const val FOCUS_COMPLETE_NOTIFICATION_ID = 1004

    fun createNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            val channel = NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.notification_channel_name),
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = context.getString(R.string.notification_channel_desc)
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            notificationManager.createNotificationChannel(channel)

            val payChannel = NotificationChannel(
                PAYMENT_CHANNEL_ID,
                "Payment Safe Mode",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Helps restore Button Assistant after UPI / banking payments"
                setShowBadge(false)
            }
            notificationManager.createNotificationChannel(payChannel)

            val focusOngoingChannel = NotificationChannel(
                FOCUS_ONGOING_CHANNEL_ID,
                "Focus Timer Progress",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Shows the live background Focus / Break countdown"
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            notificationManager.createNotificationChannel(focusOngoingChannel)

            val focusAlertChannel = NotificationChannel(
                FOCUS_ALERT_CHANNEL_ID,
                "Focus Completion Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Notifies when a background Focus or Break session completes"
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            notificationManager.createNotificationChannel(focusAlertChannel)
        }
    }

    fun buildNotification(
        context: Context,
        paymentShieldActive: Boolean = false,
        manualPaymentPause: Boolean = false
    ): Notification {
        createNotificationChannel(context)

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flag = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openAppPendingIntent = PendingIntent.getActivity(context, 0, openAppIntent, flag)

        val volDownPending = PendingIntent.getBroadcast(
            context, 1,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_VOL_DOWN
            }, flag
        )
        val volUpPending = PendingIntent.getBroadcast(
            context, 2,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_VOL_UP
            }, flag
        )
        val lockPending = PendingIntent.getBroadcast(
            context, 4,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_LOCK
            }, flag
        )
        val powerPending = PendingIntent.getBroadcast(
            context, 5,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_POWER_MENU
            }, flag
        )

        val payActionPending = PendingIntent.getBroadcast(
            context, 6,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = if (manualPaymentPause) {
                    NotificationActionReceiver.ACTION_RESUME_FROM_PAYMENT
                } else {
                    NotificationActionReceiver.ACTION_PAUSE_FOR_PAYMENT
                }
            }, flag
        )

        val title = when {
            manualPaymentPause -> "Knurlo • Payment Safe Mode"
            paymentShieldActive -> "Knurlo • Payment Shield Active"
            else -> "Knurlo"
        }
        val text = when {
            manualPaymentPause -> "Overlays hidden for safe UPI payments. Tap Resume when done."
            paymentShieldActive -> "Overlays safely hidden while payment app is open"
            else -> "Quick Volume, Power & Payment-Safe controls"
        }

        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_button)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(openAppPendingIntent)
            .addAction(R.drawable.ic_vol_down, "Vol -", volDownPending)
            .addAction(R.drawable.ic_vol_up, "Vol +", volUpPending)
            .addAction(R.drawable.ic_lock, "Lock", lockPending)
            .addAction(R.drawable.ic_power, "Power", powerPending)
            .addAction(
                R.drawable.ic_stat_button,
                if (manualPaymentPause) "Resume" else "Pay Safe",
                payActionPending
            )
            .build()
    }

    fun updateServiceNotification(
        context: Context,
        paymentShieldActive: Boolean,
        manualPaymentPause: Boolean
    ) {
        val prefs = context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean(FloatingOverlayService.KEY_NOTIFICATION_ENABLED, true)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!enabled && !FloatingOverlayService.isServiceRunning) {
            nm.cancel(NOTIFICATION_ID)
            return
        }
        nm.notify(
            NOTIFICATION_ID,
            buildNotification(context, paymentShieldActive, manualPaymentPause)
        )
    }

    fun cancelServiceNotification(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIFICATION_ID)
    }

    fun showReenableAccessibilityNotification(context: Context, paymentPkg: String) {
        createNotificationChannel(context)
        val a11yIntent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        val pending = PendingIntent.getActivity(
            context,
            99,
            a11yIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val appLabel = try {
            val info = context.packageManager.getApplicationInfo(paymentPkg, 0)
            context.packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
            "Payment app"
        }

        val notification = NotificationCompat.Builder(context, PAYMENT_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_button)
            .setContentTitle("Knurlo Paused for $appLabel")
            .setContentText("Tap here after your payment to re-enable Knurlo")
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(REENABLE_A11Y_NOTIFICATION_ID, notification)
    }

    fun cancelReenableAccessibilityPrompt(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(REENABLE_A11Y_NOTIFICATION_ID)
    }

    fun showFocusRunningNotification(
        context: Context,
        endTimeMs: Long,
        isBreak: Boolean,
        tag: String
    ) {
        createNotificationChannel(context)
        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("open_tab", 2)
        }
        val flag = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getActivity(context, 201, openAppIntent, flag)

        val pausePending = PendingIntent.getBroadcast(
            context,
            203,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_FOCUS_PAUSE
            },
            flag
        )
        val stopPending = PendingIntent.getBroadcast(
            context,
            204,
            Intent(context, NotificationActionReceiver::class.java).apply {
                action = NotificationActionReceiver.ACTION_FOCUS_STOP
            },
            flag
        )

        val title = if (isBreak) "Knurlo • Break Running" else "Knurlo • Focus ($tag)"
        val text = if (isBreak) "Break countdown active in background" else "Stay focused — tap to return to chronometer"

        val builder = NotificationCompat.Builder(context, FOCUS_ONGOING_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_button)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setWhen(endTimeMs)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setContentIntent(pending)
            .addAction(R.drawable.ic_stat_button, "Pause", pausePending)
            .addAction(R.drawable.ic_stat_button, "Stop", stopPending)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setChronometerCountDown(true)
        }

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(FOCUS_ONGOING_NOTIFICATION_ID, builder.build())
    }

    fun cancelFocusRunningNotification(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(FOCUS_ONGOING_NOTIFICATION_ID)
    }

    fun showFocusCompletedNotification(
        context: Context,
        minutes: Int,
        isBreak: Boolean,
        tag: String
    ) {
        createNotificationChannel(context)
        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("open_tab", 2)
        }
        val pending = PendingIntent.getActivity(
            context,
            202,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val title = if (isBreak) "Break Complete" else "Focus Session Complete"
        val body = if (isBreak) {
            "Finished your $minutes min break. Ready for the next focus block."
        } else {
            "Completed $minutes minutes of $tag."
        }

        val notification = NotificationCompat.Builder(context, FOCUS_ALERT_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_button)
            .setContentTitle(title)
            .setContentText(body)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(pending)
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(FOCUS_COMPLETE_NOTIFICATION_ID, notification)
    }

    fun cancelFocusCompletedNotification(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(FOCUS_COMPLETE_NOTIFICATION_ID)
    }
}
