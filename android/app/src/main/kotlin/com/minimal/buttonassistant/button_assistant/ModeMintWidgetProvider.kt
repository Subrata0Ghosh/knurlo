package com.minimal.buttonassistant.button_assistant

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Home-screen quick control widget wired to existing NotificationActionReceiver actions.
 */
class ModeMintWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_modemint_controls)
            views.setOnClickPendingIntent(
                R.id.widget_btn_vol_down,
                actionPending(context, NotificationActionReceiver.ACTION_VOL_DOWN, 801)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_vol_up,
                actionPending(context, NotificationActionReceiver.ACTION_VOL_UP, 802)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_lock,
                actionPending(context, NotificationActionReceiver.ACTION_LOCK, 803)
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_power,
                actionPending(context, NotificationActionReceiver.ACTION_POWER_MENU, 804)
            )

            val openAppIntent = Intent(context, MainActivity::class.java)
            val openAppPending = PendingIntent.getActivity(
                context,
                805,
                openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_title, openAppPending)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun actionPending(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(context, NotificationActionReceiver::class.java).apply {
            this.action = action
        }
        return PendingIntent.getBroadcast(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
