package com.technorchid.knurlo

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

data class ProfileActionItem(
    val id: String,
    val enabled: Boolean = true
)

data class AppControlProfile(
    val packageName: String,
    val appName: String,
    val preset: String = "custom", // video, navigation, reading, gaming, payment, custom, default
    val visibilityMode: String = "show", // show, hide, exclude
    val actions: List<ProfileActionItem> = ContextProfileConfig.defaultActions(),
    val pillSize: String = "inherit", // inherit, small, medium, large
    val activeOpacity: Double = -1.0, // -1.0 = inherit global
    val autoKeepAwake: Boolean = false,
    val autoExtraDim: Boolean = false,
    val extraDimOpacity: Double = 0.35,
    val updatedAtMs: Long = 0L
)

data class EffectiveProfileResolution(
    val packageName: String,
    val source: String, // "payment_shield", "excluded", "app_profile", "default", "disabled"
    val suppressAllOverlays: Boolean,
    val hideFloatingPill: Boolean,
    val profile: AppControlProfile
)

/**
 * Pure, side-effect-free resolver for unit testing and runtime dispatch.
 */
object ProfileResolver {
    fun resolve(
        packageName: String,
        isPaymentApp: Boolean,
        isManualPaymentPause: Boolean,
        contextProfilesEnabled: Boolean,
        appProfile: AppControlProfile?,
        defaultProfile: AppControlProfile
    ): EffectiveProfileResolution {
        // 1. Payment Shield & manual Pay Safe always supersede all profiles cleanly.
        if (isPaymentApp || isManualPaymentPause) {
            return EffectiveProfileResolution(
                packageName = packageName,
                source = "payment_shield",
                suppressAllOverlays = true,
                hideFloatingPill = true,
                profile = defaultProfile
            )
        }

        if (!contextProfilesEnabled || appProfile == null) {
            return EffectiveProfileResolution(
                packageName = packageName,
                source = "default",
                suppressAllOverlays = false,
                hideFloatingPill = defaultProfile.visibilityMode != "show",
                profile = defaultProfile
            )
        }

        return when (appProfile.visibilityMode) {
            "exclude" -> EffectiveProfileResolution(
                packageName = packageName,
                source = "excluded",
                suppressAllOverlays = true,
                hideFloatingPill = true,
                profile = appProfile
            )
            "hide" -> EffectiveProfileResolution(
                packageName = packageName,
                source = "app_profile",
                suppressAllOverlays = false,
                hideFloatingPill = true,
                profile = appProfile
            )
            else -> EffectiveProfileResolution(
                packageName = packageName,
                source = "app_profile",
                suppressAllOverlays = false,
                hideFloatingPill = false,
                profile = appProfile
            )
        }
    }
}

object ContextProfileConfig {
    const val KEY_PROFILES_ENABLED = "context_profiles_enabled"
    const val KEY_APP_PROFILES_JSON = "context_app_profiles_json"
    const val KEY_DEFAULT_PROFILE_JSON = "context_default_profile_json"
    const val DEFAULT_PACKAGE = "__default__"

    val ALL_ACTION_IDS = listOf(
        "lock",
        "power",
        "screenshot",
        "volume_up",
        "volume_down",
        "volume_mute",
        "volume_panel",
        "extra_dim",
        "keep_awake",
        "flashlight",
        "pay_safe",
        "hide_30m",
        "nav_home",
        "nav_back",
        "nav_recents",
        "notif_shade",
        "quick_settings"
    )

    fun defaultActions(): List<ProfileActionItem> = listOf(
        ProfileActionItem("lock", true),
        ProfileActionItem("power", true),
        ProfileActionItem("screenshot", true),
        ProfileActionItem("volume_down", true),
        ProfileActionItem("volume_up", true),
        ProfileActionItem("volume_mute", true),
        ProfileActionItem("extra_dim", true),
        ProfileActionItem("keep_awake", true),
        ProfileActionItem("flashlight", false),
        ProfileActionItem("volume_panel", false),
        ProfileActionItem("pay_safe", true),
        ProfileActionItem("hide_30m", true),
        ProfileActionItem("nav_back", false),
        ProfileActionItem("nav_home", false),
        ProfileActionItem("nav_recents", false),
        ProfileActionItem("notif_shade", false),
        ProfileActionItem("quick_settings", false)
    )

    fun builtInDefaultProfile(context: Context? = null): AppControlProfile {
        if (context == null) {
            return AppControlProfile(
                packageName = DEFAULT_PACKAGE,
                appName = "Default Console",
                preset = "default"
            )
        }
        val prefs = AppShieldConfig.prefs(context)
        val actions = listOf(
            ProfileActionItem("lock", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_LOCK, true)),
            ProfileActionItem("power", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_POWER, true)),
            ProfileActionItem("screenshot", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_SCREENSHOT, true)),
            ProfileActionItem("volume_down", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, true)),
            ProfileActionItem("volume_up", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, true)),
            ProfileActionItem("volume_mute", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, true)),
            ProfileActionItem("extra_dim", true),
            ProfileActionItem("keep_awake", true),
            ProfileActionItem("flashlight", false),
            ProfileActionItem("volume_panel", false),
            ProfileActionItem("pay_safe", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_PAYSAFE, true)),
            ProfileActionItem("hide_30m", prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_HIDE, true)),
            ProfileActionItem("nav_back", false),
            ProfileActionItem("nav_home", false),
            ProfileActionItem("nav_recents", false),
            ProfileActionItem("notif_shade", false),
            ProfileActionItem("quick_settings", false)
        )
        return AppControlProfile(
            packageName = DEFAULT_PACKAGE,
            appName = "Default Console",
            preset = "default",
            visibilityMode = "show",
            actions = actions
        )
    }

    fun isEnabled(context: Context): Boolean =
        AppShieldConfig.prefs(context).getBoolean(KEY_PROFILES_ENABLED, true)

    fun setEnabled(context: Context, enabled: Boolean) {
        AppShieldConfig.prefs(context).edit().putBoolean(KEY_PROFILES_ENABLED, enabled).apply()
    }

    fun getDefaultProfile(context: Context): AppControlProfile {
        val raw = AppShieldConfig.prefs(context).getString(KEY_DEFAULT_PROFILE_JSON, null)
        if (raw.isNullOrBlank()) return builtInDefaultProfile(context)
        return try {
            fromJsonObject(JSONObject(raw))
        } catch (_: Exception) {
            builtInDefaultProfile(context)
        }
    }

    fun getAllProfiles(context: Context): List<AppControlProfile> {
        val raw = AppShieldConfig.prefs(context).getString(KEY_APP_PROFILES_JSON, null)
            ?: return emptyList()
        return parseProfileArray(raw)
    }

    fun parseProfileArray(raw: String): List<AppControlProfile> {
        return try {
            val arr = JSONArray(raw)
            val list = mutableListOf<AppControlProfile>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val parsed = fromJsonObject(obj)
                if (parsed.packageName.isNotBlank()) list.add(parsed)
            }
            list
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun getProfileForPackage(context: Context, packageName: String): AppControlProfile? {
        if (packageName == DEFAULT_PACKAGE) return getDefaultProfile(context)
        return getAllProfiles(context).firstOrNull { it.packageName == packageName }
    }

    fun saveProfile(context: Context, profile: AppControlProfile) {
        if (profile.packageName == DEFAULT_PACKAGE) {
            AppShieldConfig.prefs(context).edit()
                .putString(KEY_DEFAULT_PROFILE_JSON, toJsonObject(profile).toString())
                .apply()
            syncDefaultProfileToControlPad(context, profile)
            return
        }
        val list = getAllProfiles(context).filter { it.packageName != profile.packageName }.toMutableList()
        list.add(profile)
        saveProfileList(context, list)
    }

    fun syncControlPadToDefaultProfile(context: Context) {
        val prefs = AppShieldConfig.prefs(context)
        val raw = prefs.getString(KEY_DEFAULT_PROFILE_JSON, null) ?: return
        val current = try {
            fromJsonObject(JSONObject(raw))
        } catch (_: Exception) {
            return
        }
        val showLock = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_LOCK, true)
        val showPower = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_POWER, true)
        val showVolume = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_VOLUME, true)
        val showShot = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_SCREENSHOT, true)
        val showPay = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_PAYSAFE, true)
        val showHide = prefs.getBoolean(FloatingOverlayService.KEY_PAD_SHOW_HIDE, true)

        val updatedActions = current.actions.map { item ->
            when (item.id) {
                "lock" -> item.copy(enabled = showLock)
                "power" -> item.copy(enabled = showPower)
                "volume_down", "volume_up", "volume_mute" -> item.copy(enabled = showVolume)
                "screenshot" -> item.copy(enabled = showShot)
                "pay_safe" -> item.copy(enabled = showPay)
                "hide_30m" -> item.copy(enabled = showHide)
                else -> item
            }
        }
        prefs.edit()
            .putString(KEY_DEFAULT_PROFILE_JSON, toJsonObject(current.copy(actions = updatedActions)).toString())
            .apply()
    }

    fun syncDefaultProfileToControlPad(context: Context, profile: AppControlProfile) {
        if (profile.packageName != DEFAULT_PACKAGE) return
        val enabled = profile.actions.filter { it.enabled }.map { it.id }.toSet()
        AppShieldConfig.prefs(context).edit()
            .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_LOCK, enabled.contains("lock"))
            .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_POWER, enabled.contains("power"))
            .putBoolean(
                FloatingOverlayService.KEY_PAD_SHOW_VOLUME,
                enabled.contains("volume_down") || enabled.contains("volume_up") || enabled.contains("volume_mute")
            )
            .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_SCREENSHOT, enabled.contains("screenshot"))
            .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_PAYSAFE, enabled.contains("pay_safe"))
            .putBoolean(FloatingOverlayService.KEY_PAD_SHOW_HIDE, enabled.contains("hide_30m"))
            .apply()
    }

    fun deleteProfile(context: Context, packageName: String) {
        if (packageName == DEFAULT_PACKAGE) {
            AppShieldConfig.prefs(context).edit().remove(KEY_DEFAULT_PROFILE_JSON).apply()
            return
        }
        val list = getAllProfiles(context).filter { it.packageName != packageName }
        saveProfileList(context, list)
    }

    private fun saveProfileList(context: Context, profiles: List<AppControlProfile>) {
        val arr = JSONArray()
        profiles.forEach { arr.put(toJsonObject(it)) }
        AppShieldConfig.prefs(context).edit()
            .putString(KEY_APP_PROFILES_JSON, arr.toString())
            .apply()
    }

    fun resolveForPackage(context: Context, packageName: String): EffectiveProfileResolution {
        val payment = AppShieldConfig.isPaymentApp(context, packageName)
        val manualPause = AppShieldConfig.isManualPaymentPauseActive(context)
        val enabled = isEnabled(context)
        val appProf = if (packageName.isNotBlank()) getProfileForPackage(context, packageName) else null
        val defProf = getDefaultProfile(context)
        return ProfileResolver.resolve(
            packageName = packageName,
            isPaymentApp = payment,
            isManualPaymentPause = manualPause,
            contextProfilesEnabled = enabled,
            appProfile = appProf,
            defaultProfile = defProf
        )
    }

    fun toMap(profile: AppControlProfile): Map<String, Any> {
        return mapOf(
            "packageName" to profile.packageName,
            "appName" to profile.appName,
            "preset" to profile.preset,
            "visibilityMode" to profile.visibilityMode,
            "actions" to profile.actions.map { mapOf("id" to it.id, "enabled" to it.enabled) },
            "pillSize" to profile.pillSize,
            "activeOpacity" to profile.activeOpacity,
            "autoKeepAwake" to profile.autoKeepAwake,
            "autoExtraDim" to profile.autoExtraDim,
            "extraDimOpacity" to profile.extraDimOpacity,
            "updatedAtMs" to profile.updatedAtMs
        )
    }

    fun fromMap(map: Map<String, Any?>): AppControlProfile {
        val pkg = (map["packageName"] as? String)?.trim() ?: ""
        val name = (map["appName"] as? String)?.trim() ?: pkg
        val preset = (map["preset"] as? String) ?: "custom"
        val vis = (map["visibilityMode"] as? String) ?: "show"
        val size = (map["pillSize"] as? String) ?: "inherit"
        val opacity = (map["activeOpacity"] as? Number)?.toDouble() ?: -1.0
        val autoAwake = (map["autoKeepAwake"] as? Boolean) ?: false
        val autoDim = (map["autoExtraDim"] as? Boolean) ?: false
        val dimOp = ((map["extraDimOpacity"] as? Number)?.toDouble() ?: 0.35).coerceIn(0.1, 0.75)
        val updated = (map["updatedAtMs"] as? Number)?.toLong() ?: System.currentTimeMillis()
        val rawActions = map["actions"] as? List<*>
        val parsedActions = rawActions?.mapNotNull { entry ->
            val m = entry as? Map<*, *> ?: return@mapNotNull null
            val id = (m["id"] as? String)?.trim() ?: return@mapNotNull null
            if (!ALL_ACTION_IDS.contains(id)) return@mapNotNull null
            ProfileActionItem(id = id, enabled = (m["enabled"] as? Boolean) ?: true)
        }?.takeIf { it.isNotEmpty() } ?: defaultActions()

        return AppControlProfile(
            packageName = pkg,
            appName = name,
            preset = preset,
            visibilityMode = vis,
            actions = parsedActions,
            pillSize = size,
            activeOpacity = opacity,
            autoKeepAwake = autoAwake,
            autoExtraDim = autoDim,
            extraDimOpacity = dimOp,
            updatedAtMs = updated
        )
    }

    fun toJsonObject(profile: AppControlProfile): JSONObject {
        val actionsArr = JSONArray()
        profile.actions.forEach {
            actionsArr.put(JSONObject().apply {
                put("id", it.id)
                put("enabled", it.enabled)
            })
        }
        return JSONObject().apply {
            put("packageName", profile.packageName)
            put("appName", profile.appName)
            put("preset", profile.preset)
            put("visibilityMode", profile.visibilityMode)
            put("actions", actionsArr)
            put("pillSize", profile.pillSize)
            put("activeOpacity", profile.activeOpacity)
            put("autoKeepAwake", profile.autoKeepAwake)
            put("autoExtraDim", profile.autoExtraDim)
            put("extraDimOpacity", profile.extraDimOpacity)
            put("updatedAtMs", profile.updatedAtMs)
        }
    }

    fun fromJsonObject(obj: JSONObject): AppControlProfile {
        val pkg = obj.optString("packageName", "")
        val name = obj.optString("appName", pkg)
        val preset = obj.optString("preset", "custom")
        val vis = obj.optString("visibilityMode", "show")
        val size = obj.optString("pillSize", "inherit")
        val opacity = obj.optDouble("activeOpacity", -1.0)
        val autoAwake = obj.optBoolean("autoKeepAwake", false)
        val autoDim = obj.optBoolean("autoExtraDim", false)
        val dimOp = obj.optDouble("extraDimOpacity", 0.35).coerceIn(0.1, 0.75)
        val updated = obj.optLong("updatedAtMs", 0L)
        val arr = obj.optJSONArray("actions")
        val actions = mutableListOf<ProfileActionItem>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val id = item.optString("id", "")
                if (ALL_ACTION_IDS.contains(id)) {
                    actions.add(ProfileActionItem(id, item.optBoolean("enabled", true)))
                }
            }
        }
        return AppControlProfile(
            packageName = pkg,
            appName = name,
            preset = preset,
            visibilityMode = vis,
            actions = if (actions.isEmpty()) defaultActions() else actions,
            pillSize = size,
            activeOpacity = opacity,
            autoKeepAwake = autoAwake,
            autoExtraDim = autoDim,
            extraDimOpacity = dimOp,
            updatedAtMs = updated
        )
    }
}
