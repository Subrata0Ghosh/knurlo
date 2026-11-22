package com.minimal.buttonassistant.button_assistant

import android.service.quicksettings.TileService
import android.widget.Toast

/**
 * Quick Settings Tile to Lock Screen with zero screen occlusion!
 * Accessible directly from notification shade during games / fullscreen video.
 */
class LockScreenTileService : TileService() {
    override fun onClick() {
        super.onClick()
        val service = ButtonAccessibilityService.instance
        if (service != null) {
            service.lockScreen()
        } else {
            Toast.makeText(this, "Enable Button Assistant in Accessibility Settings to lock", Toast.LENGTH_SHORT).show()
        }
    }
}
