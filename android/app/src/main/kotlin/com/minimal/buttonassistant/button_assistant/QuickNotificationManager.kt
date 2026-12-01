package com.minimal.buttonassistant.button_assistant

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
    const val NOTIFICATION_ID = 1001
    const val REENABLE_A11Y_NOTIFICATION_ID = 1002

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
            manualPaymentPause -> "Azovyn • Payment Safe Mode"
            paymentShieldActive -> "Azovyn • Payment Shield Active"
            else -> "Azovyn"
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
            .setContentTitle("Azovyn Paused for $appLabel")
            .setContentText("Tap here after your payment to re-enable Azovyn")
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
}
