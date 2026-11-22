package com.minimal.buttonassistant.button_assistant

import android.service.quicksettings.TileService
import android.widget.Toast

/**
 * Quick Settings Tile to show native Power / Restart / Emergency Dialog!
 */
class PowerMenuTileService : TileService() {
    override fun onClick() {
        super.onClick()
        val service = ButtonAccessibilityService.instance
        if (service != null) {
            service.showPowerMenu()
        } else {
            Toast.makeText(this, "Enable Button Assistant in Accessibility Settings for Power Menu", Toast.LENGTH_SHORT).show()
        }
    }
}
