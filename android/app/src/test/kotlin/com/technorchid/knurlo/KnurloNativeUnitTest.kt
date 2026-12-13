package com.technorchid.knurlo

import org.junit.Assert.*
import org.junit.Test

class KnurloNativeUnitTest {

    @Test
    fun profileResolver_paymentShieldAlwaysOverridesShowProfile() {
        val defaultProfile = ContextProfileConfig.builtInDefaultProfile()
        val youtubeShow = AppControlProfile(
            packageName = "com.google.android.youtube",
            appName = "YouTube",
            preset = "video",
            visibilityMode = "show",
            autoKeepAwake = true
        )

        val res = ProfileResolver.resolve(
            packageName = "com.google.android.youtube",
            isPaymentApp = false,
            isManualPaymentPause = true,
            contextProfilesEnabled = true,
            appProfile = youtubeShow,
            defaultProfile = defaultProfile
        )

        assertEquals("payment_shield", res.source)
        assertTrue(res.suppressAllOverlays)
        assertTrue(res.hideFloatingPill)
    }

    @Test
    fun profileResolver_bankingPackageSuppressesOverlays() {
        val defaultProfile = ContextProfileConfig.builtInDefaultProfile()
        val bankCustom = AppControlProfile(
            packageName = "com.phonepe.app",
            appName = "PhonePe",
            preset = "custom",
            visibilityMode = "show"
        )

        val res = ProfileResolver.resolve(
            packageName = "com.phonepe.app",
            isPaymentApp = true,
            isManualPaymentPause = false,
            contextProfilesEnabled = true,
            appProfile = bankCustom,
            defaultProfile = defaultProfile
        )

        assertEquals("payment_shield", res.source)
        assertTrue(res.suppressAllOverlays)
        assertTrue(res.hideFloatingPill)
    }

    @Test
    fun profileResolver_excludedAppSuppressesPillAndOverlays() {
        val defaultProfile = ContextProfileConfig.builtInDefaultProfile()
        val gameExcluded = AppControlProfile(
            packageName = "com.example.game",
            appName = "Game",
            preset = "gaming",
            visibilityMode = "exclude",
            autoKeepAwake = true
        )

        val res = ProfileResolver.resolve(
            packageName = "com.example.game",
            isPaymentApp = false,
            isManualPaymentPause = false,
            contextProfilesEnabled = true,
            appProfile = gameExcluded,
            defaultProfile = defaultProfile
        )

        assertEquals("excluded", res.source)
        assertTrue(res.suppressAllOverlays)
        assertTrue(res.hideFloatingPill)
    }

    @Test
    fun profileResolver_hideModeHidesPillWithoutSuppressingAllOverlays() {
        val defaultProfile = ContextProfileConfig.builtInDefaultProfile()
        val readerHide = AppControlProfile(
            packageName = "org.read.app",
            appName = "Reader",
            preset = "reading",
            visibilityMode = "hide",
            autoExtraDim = true
        )

        val res = ProfileResolver.resolve(
            packageName = "org.read.app",
            isPaymentApp = false,
            isManualPaymentPause = false,
            contextProfilesEnabled = true,
            appProfile = readerHide,
            defaultProfile = defaultProfile
        )

        assertEquals("app_profile", res.source)
        assertFalse(res.suppressAllOverlays)
        assertTrue(res.hideFloatingPill)
    }

    @Test
    fun profileResolver_fallsBackToDefaultWhenDisabledOrUnconfigured() {
        val defaultProfile = ContextProfileConfig.builtInDefaultProfile()
        val mapsProfile = AppControlProfile(
            packageName = "com.google.android.apps.maps",
            appName = "Maps",
            preset = "navigation",
            visibilityMode = "show",
            autoKeepAwake = true
        )

        val whenDisabled = ProfileResolver.resolve(
            packageName = "com.google.android.apps.maps",
            isPaymentApp = false,
            isManualPaymentPause = false,
            contextProfilesEnabled = false,
            appProfile = mapsProfile,
            defaultProfile = defaultProfile
        )
        assertEquals("default", whenDisabled.source)
        assertEquals(ContextProfileConfig.DEFAULT_PACKAGE, whenDisabled.profile.packageName)

        val whenUnconfigured = ProfileResolver.resolve(
            packageName = "com.unknown.app",
            isPaymentApp = false,
            isManualPaymentPause = false,
            contextProfilesEnabled = true,
            appProfile = null,
            defaultProfile = defaultProfile
        )
        assertEquals("default", whenUnconfigured.source)
    }

    @Test
    fun contextProfileJsonRoundTrip_preservesActionOrderAndOverrides() {
        val input = AppControlProfile(
            packageName = "com.google.android.apps.maps",
            appName = "Maps",
            preset = "navigation",
            visibilityMode = "show",
            actions = listOf(
                ProfileActionItem("keep_awake", true),
                ProfileActionItem("volume_up", true),
                ProfileActionItem("lock", false)
            ),
            pillSize = "large",
            activeOpacity = 0.85,
            autoKeepAwake = true,
            autoExtraDim = false,
            extraDimOpacity = 0.45,
            updatedAtMs = 123456789L
        )

        val jsonObj = ContextProfileConfig.toJsonObject(input)
        val restored = ContextProfileConfig.fromJsonObject(jsonObj)

        assertEquals(input.packageName, restored.packageName)
        assertEquals(input.appName, restored.appName)
        assertEquals(input.preset, restored.preset)
        assertEquals(input.pillSize, restored.pillSize)
        assertEquals(input.activeOpacity, restored.activeOpacity, 0.001)
        assertTrue(restored.autoKeepAwake)
        assertEquals(3, restored.actions.size)
        assertEquals("keep_awake", restored.actions[0].id)
        assertEquals("lock", restored.actions[2].id)
        assertFalse(restored.actions[2].enabled)
    }

    @Test
    fun contextProfileFromMap_filtersInvalidActionIds() {
        val rawMap = mapOf(
            "packageName" to "com.test.app",
            "appName" to "Test App",
            "actions" to listOf(
                mapOf("id" to "invalid_hack", "enabled" to true),
                mapOf("id" to "extra_dim", "enabled" to true)
            )
        )
        val profile = ContextProfileConfig.fromMap(rawMap)
        assertEquals(1, profile.actions.size)
        assertEquals("extra_dim", profile.actions.first().id)
    }

    @Test
    fun websiteRuleNormalization_stripsSchemeAndWwwSafely() {
        assertEquals("reddit.com/r/all", AppShieldConfig.normalizeWebsiteRule("https://www.Reddit.com/r/all/"))
        assertEquals("youtube.com", AppShieldConfig.normalizeWebsiteRule("http://youtube.com/?v=1"))
        assertEquals("", AppShieldConfig.normalizeWebsiteRule("invalid space domain.com"))
        assertEquals("", AppShieldConfig.normalizeWebsiteRule("localhost"))
    }

    @Test
    fun contextProfileCatalog_includesNavigationAndShadeActions() {
        assertTrue(ContextProfileConfig.ALL_ACTION_IDS.contains("nav_back"))
        assertTrue(ContextProfileConfig.ALL_ACTION_IDS.contains("nav_home"))
        assertTrue(ContextProfileConfig.ALL_ACTION_IDS.contains("nav_recents"))
        assertTrue(ContextProfileConfig.ALL_ACTION_IDS.contains("notif_shade"))
        assertTrue(ContextProfileConfig.ALL_ACTION_IDS.contains("quick_settings"))
    }
}
