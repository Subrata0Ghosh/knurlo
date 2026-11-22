package com.minimal.buttonassistant.button_assistant

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import android.service.quicksettings.TileService

/**
 * Quick Settings Tile to open System Volume Panel or toggle Mute!
 */
class VolumeTileService : TileService() {
    override fun onClick() {
        super.onClick()
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // Android 10+ Volume Panel
            val panelIntent = Intent(Settings.Panel.ACTION_VOLUME).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivityAndCollapse(panelIntent)
        } else {
            // Adjust volume and show system UI
            audioManager.adjustVolume(
                AudioManager.ADJUST_SAME,
                AudioManager.FLAG_SHOW_UI
            )
        }
    }
}
