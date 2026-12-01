package com.minimal.buttonassistant.button_assistant

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent
import android.widget.Toast

/**
 * Optional Android Device Administrator receiver used to prevent accidental
 * uninstallation of Knurlo while Strict Focus Lock is active.
 */
class AzovynDeviceAdminReceiver : DeviceAdminReceiver() {
    override fun onEnabled(context: Context, intent: Intent) {
        super.onEnabled(context, intent)
        Toast.makeText(
            context,
            "Knurlo Uninstall Protection enabled",
            Toast.LENGTH_SHORT
        ).show()
    }

    override fun onDisableRequested(context: Context, intent: Intent): CharSequence {
        if (AppShieldConfig.isStrictLockActive(context)) {
            val remaining = AppShieldConfig.formatRemainingTime(
                AppShieldConfig.getStrictLockRemainingSeconds(context)
            )
            return "Strict Focus Lock is active ($remaining left). You can deactivate and uninstall Knurlo once the focus period finishes."
        }
        return "Disabling this will allow Knurlo to be uninstalled."
    }

    override fun onDisabled(context: Context, intent: Intent) {
        super.onDisabled(context, intent)
        Toast.makeText(
            context,
            "Knurlo Uninstall Protection turned off",
            Toast.LENGTH_SHORT
        ).show()
    }
}
