package com.minimal.buttonassistant.button_assistant

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

/**
 * Manages the persistent notification with instant action buttons.
 * In fullscreen apps / games / video players, this notification is naturally hidden
 * and never blocks the screen, but can be pulled down in half a second to adjust volume or lock screen!
 */
object QuickNotificationManager {

    const val CHANNEL_ID = "button_assistant_controls_channel"
    const val NOTIFICATION_ID = 1001

    fun createNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val name = context.getString(R.string.notification_channel_name)
            val descriptionText = context.getString(R.string.notification_channel_desc)
            val importance = NotificationManager.IMPORTANCE_LOW
            val channel = NotificationChannel(CHANNEL_ID, name, importance).apply {
                description = descriptionText
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            val notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }

    fun buildNotification(context: Context): Notification {
        createNotificationChannel(context)

        // Activity Intent to open main app when tapping notification body
        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openAppPendingIntent = PendingIntent.getActivity(
            context,
            0,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val flag = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        // Vol - Intent
        val volDownIntent = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_VOL_DOWN
        }
        val volDownPending = PendingIntent.getBroadcast(context, 1, volDownIntent, flag)

        // Vol + Intent
        val volUpIntent = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_VOL_UP
        }
        val volUpPending = PendingIntent.getBroadcast(context, 2, volUpIntent, flag)

        // Mute Intent
        val muteIntent = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_VOL_MUTE
        }
        val mutePending = PendingIntent.getBroadcast(context, 3, muteIntent, flag)

        // Lock Intent
        val lockIntent = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_LOCK
        }
        val lockPending = PendingIntent.getBroadcast(context, 4, lockIntent, flag)

        // Power Menu Intent
        val powerIntent = Intent(context, NotificationActionReceiver::class.java).apply {
            action = NotificationActionReceiver.ACTION_POWER_MENU
        }
        val powerPending = PendingIntent.getBroadcast(context, 5, powerIntent, flag)

        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_button)
            .setContentTitle("Button Assistant")
            .setContentText("Quick Volume & Power key controls")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(openAppPendingIntent)
            .addAction(R.drawable.ic_vol_down, "Vol -", volDownPending)
            .addAction(R.drawable.ic_vol_up, "Vol +", volUpPending)
            .addAction(R.drawable.ic_vol_mute, "Mute", mutePending)
            .addAction(R.drawable.ic_lock, "Lock", lockPending)
            .addAction(R.drawable.ic_power, "Power", powerPending)
            .build()
    }
}
