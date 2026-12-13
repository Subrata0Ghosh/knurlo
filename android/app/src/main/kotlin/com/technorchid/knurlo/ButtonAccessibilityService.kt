package com.technorchid.knurlo

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Core Accessibility Service providing:
 * 1. Hardware button replacements (Lock Screen, Power Dialog, Screenshot, Volume)
 * 2. Payment & Banking Shield: auto-hides all overlays when PhonePe/Paytm/UPI apps open
 * 3. Scheduled App Blocker: restricts selected apps during configured time windows
 * 4. All-App Short-Video Blocker & Daily Scroll Limiter (YouTube Shorts only, Instagram Reels only,
 *    Facebook Reels only, Snapchat Spotlight, TikTok/Moj/Josh, and custom apps)
 */
class ButtonAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "ButtonA11yService"

        @Volatile
        var instance: ButtonAccessibilityService? = null
            private set

        fun isRunning(): Boolean = instance != null

        fun isAccessibilityPermissionGranted(context: Context): Boolean {
            val expectedServiceName =
                "${context.packageName}/${ButtonAccessibilityService::class.java.canonicalName}"
            val enabledServices = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            ) ?: return false

            val colonSplitter = TextUtils.SimpleStringSplitter(':')
            colonSplitter.setString(enabledServices)
            while (colonSplitter.hasNext()) {
                val componentName = colonSplitter.next()
                if (componentName.equals(expectedServiceName, ignoreCase = true) ||
                    componentName.contains(ButtonAccessibilityService::class.java.simpleName)
                ) {
                    return true
                }
            }
            return false
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var isInPaymentApp = false
    private var lastNonTransientPackage: String = ""
    private var lastForegroundReportedPkg: String = ""
    private var lastBlockedLaunchMs: Long = 0L
    private var lastWebsiteScanMs: Long = 0L
    private var lastTamperScanMs: Long = 0L
    private var lastAppLimitCheckPkg: String = ""
    private var lastAppLimitCheckMs: Long = 0L

    // Short-Video tracking state
    private var wasInShortFeed = false
    private var lastShortFeedPkg: String = ""
    private var lastShortCountedMs: Long = 0L
    private var lastShortsBackActionMs: Long = 0L
    private var consecutiveShortsHits = 0

    private val restoreOverlayRunnable = Runnable {
        isInPaymentApp = false
        OverlayController.setPaymentShieldActive(this, false)
    }

    private var lastTamperPkg: String = ""
    private val delayedTamperScanRunnable = Runnable {
        val pkg = lastTamperPkg
        if (pkg.isNotEmpty() && AppShieldConfig.isStrictLockActive(this) && isSettingsOrInstallerPackage(pkg)) {
            handleStrictSettingsTamperGuard(pkg, event = null, fromDelayed = true)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        ReliabilityEngine.recordA11yConnected(this)
        QuickNotificationManager.cancelReenableAccessibilityPrompt(this)
        OverlayController.onAccessibilityConnected(this)
        Log.d(TAG, "ButtonAccessibilityService connected and ready")
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        OverlayController.onConfigurationChanged(this, newConfig)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val pkg = event.packageName?.toString() ?: return

        if (isTransientSystemOrIme(pkg)) {
            return
        }
        ReliabilityEngine.touchA11yEvent(this)

        // 1. PAYMENT & BANKING SHIELD (Highest Priority)
        if (AppShieldConfig.isPaymentApp(this, pkg)) {
            handler.removeCallbacks(restoreOverlayRunnable)
            lastNonTransientPackage = pkg
            if (lastForegroundReportedPkg != pkg) {
                lastForegroundReportedPkg = pkg
                OverlayController.onForegroundPackageChanged(this, pkg)
            }
            if (!isInPaymentApp) {
                isInPaymentApp = true
                val autoHide = AppShieldConfig.prefs(this)
                    .getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_HIDE, true)
                if (autoHide) {
                    OverlayController.setPaymentShieldActive(this, true)
                }

                val autoPauseA11y = AppShieldConfig.prefs(this)
                    .getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_PAUSE_A11Y, false)
                if (autoPauseA11y && !AppShieldConfig.isStrictLockActive(this) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    QuickNotificationManager.showReenableAccessibilityNotification(this, pkg)
                    disableSelf()
                }
            }
            return
        }

        if (isInPaymentApp && pkg != packageName) {
            handler.removeCallbacks(restoreOverlayRunnable)
            handler.postDelayed(restoreOverlayRunnable, 600L)
        }

        if (lastForegroundReportedPkg != pkg && event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            lastForegroundReportedPkg = pkg
            OverlayController.onForegroundPackageChanged(this, pkg)
        }
        if (pkg != packageName) {
            lastNonTransientPackage = pkg
        }

        // 2. STRICT FOCUS LOCK SETTINGS & UNINSTALL TAMPER GUARD
        if ((event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED ||
                event.eventType == AccessibilityEvent.TYPE_VIEW_SCROLLED) &&
            AppShieldConfig.isStrictLockActive(this) &&
            isSettingsOrInstallerPackage(pkg)
        ) {
            if (handleStrictSettingsTamperGuard(pkg, event, fromDelayed = false)) {
                return
            }
        }

        // 3. SCHEDULED APP BLOCKER & DAILY APP TIME LIMITS
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
            event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            val blockReason = AppShieldConfig.getActiveBlockReason(this, pkg)
            if (blockReason != null) {
                val now = System.currentTimeMillis()
                if (now - lastBlockedLaunchMs > 1000L) {
                    lastBlockedLaunchMs = now
                    val appLabel = resolveAppName(pkg)
                    launchBlockedScreen(
                        badge = "SCHEDULED APP BLOCK",
                        title = "$appLabel is Restricted",
                        subtitle = "Blocked under \"$blockReason\".\nStay focused on what matters right now.",
                        isShorts = false
                    )
                }
                return
            }

            val now = System.currentTimeMillis()
            val limits = AppShieldConfig.getAppDailyLimits(this)
            if (limits.containsKey(pkg) &&
                (pkg != lastAppLimitCheckPkg || now - lastAppLimitCheckMs > 4000L)
            ) {
                lastAppLimitCheckPkg = pkg
                lastAppLimitCheckMs = now
                val exceeded = AppShieldConfig.checkExceededDailyAppLimit(this, pkg)
                if (exceeded != null && now - lastBlockedLaunchMs > 1000L) {
                    lastBlockedLaunchMs = now
                    val appLabel = resolveAppName(pkg)
                    launchBlockedScreen(
                        badge = "DAILY APP LIMIT",
                        title = "$appLabel Limit Reached",
                        subtitle = "Used ${exceeded.first}m / ${exceeded.second}m today.\nResets automatically at midnight.",
                        isShorts = false
                    )
                    return
                }
            }
        }

        // 4. WEBSITE BLOCKER (Only specific specified websites in mobile browsers)
        if ((event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) &&
            AppShieldConfig.isBrowserPackage(pkg) &&
            AppShieldConfig.isWebsiteBlockerCurrentlyActive(this)
        ) {
            if (handleBrowserWebsiteBlock(pkg)) {
                return
            }
        }

        // 5. ALL-APP SHORT-VIDEO BLOCKER & DAILY LIMIT
        handleShortVideoEvent(pkg, event)
    }

    private enum class ShortFeedKind {
        NONE,
        YOUTUBE_SHORTS,
        INSTAGRAM_REELS,
        FACEBOOK_REELS,
        SNAPCHAT_SPOTLIGHT,
        FULL_SHORT_APP
    }

    private fun handleShortVideoEvent(pkg: String, event: AccessibilityEvent) {
        if (pkg == packageName || AppShieldConfig.SYSTEM_SAFE_PACKAGES.contains(pkg)) {
            wasInShortFeed = false
            consecutiveShortsHits = 0
            return
        }

        val mode = AppShieldConfig.getShortsMode(this)
        if (mode == "off") {
            wasInShortFeed = false
            return
        }

        val p = AppShieldConfig.prefs(this)
        val detectResult: Pair<ShortFeedKind, String> = when {
            AppShieldConfig.YOUTUBE_PACKAGES.contains(pkg) -> {
                if (!p.getBoolean(AppShieldConfig.KEY_SHORTS_YOUTUBE, true)) {
                    Pair(ShortFeedKind.NONE, "")
                } else if (
                    hasNodeMatching(
                        viewIdTokens = listOf(
                            "reel_recycler",
                            "reel_watch_player",
                            "reel_player_page",
                            "shorts_player",
                            "shorts_pivot_button",
                            "reel_progress_bar"
                        ),
                        requiredDescGroups = listOf(
                            listOf("like this video", "dislike this video"),
                            listOf("remix this video", "shorts")
                        )
                    )
                ) {
                    Pair(ShortFeedKind.YOUTUBE_SHORTS, "YouTube Shorts")
                } else {
                    Pair(ShortFeedKind.NONE, "")
                }
            }
            AppShieldConfig.INSTAGRAM_PACKAGES.contains(pkg) -> {
                if (!p.getBoolean(AppShieldConfig.KEY_SHORTS_INSTAGRAM, true)) {
                    Pair(ShortFeedKind.NONE, "")
                } else if (
                    hasNodeMatching(
                        viewIdTokens = listOf(
                            "clips_viewer",
                            "clips_video_container",
                            "clips_media_container",
                            "clips_ufi",
                            "clips_author_info",
                            "clips_overlay",
                            "reel_viewer"
                        ),
                        requiredDescGroups = listOf(
                            listOf("reels", "audio is"),
                            listOf("reels", "remix")
                        )
                    )
                ) {
                    Pair(ShortFeedKind.INSTAGRAM_REELS, "Instagram Reels")
                } else {
                    Pair(ShortFeedKind.NONE, "")
                }
            }
            AppShieldConfig.FACEBOOK_PACKAGES.contains(pkg) -> {
                if (!p.getBoolean(AppShieldConfig.KEY_SHORTS_FACEBOOK, true)) {
                    Pair(ShortFeedKind.NONE, "")
                } else if (hasNodeMatching(listOf("fb_shorts", "reels_viewer", "short_form_video", "reels_player"))) {
                    Pair(ShortFeedKind.FACEBOOK_REELS, "Facebook Reels")
                } else {
                    Pair(ShortFeedKind.NONE, "")
                }
            }
            AppShieldConfig.SNAPCHAT_PACKAGES.contains(pkg) -> {
                if (!p.getBoolean(AppShieldConfig.KEY_SHORTS_SNAPCHAT, false)) {
                    Pair(ShortFeedKind.NONE, "")
                } else if (hasNodeMatching(listOf("spotlight_", "spotlight_opera", "spotlight_player"))) {
                    Pair(ShortFeedKind.SNAPCHAT_SPOTLIGHT, "Snapchat Spotlight")
                } else {
                    Pair(ShortFeedKind.NONE, "")
                }
            }
            (p.getBoolean(AppShieldConfig.KEY_SHORTS_DEDICATED, true) &&
                AppShieldConfig.DEDICATED_SHORT_VIDEO_PACKAGES.contains(pkg)) ||
                AppShieldConfig.getShortsCustomApps(this).contains(pkg) -> {
                Pair(ShortFeedKind.FULL_SHORT_APP, resolveAppName(pkg))
            }
            else -> Pair(ShortFeedKind.NONE, "")
        }

        val kind = detectResult.first
        val feedLabel = detectResult.second
        if (kind == ShortFeedKind.NONE) {
            wasInShortFeed = false
            consecutiveShortsHits = 0
            return
        }

        val now = System.currentTimeMillis()
        if (lastShortFeedPkg != pkg) {
            wasInShortFeed = false
            consecutiveShortsHits = 0
            lastShortFeedPkg = pkg
        }

        if (mode == "block") {
            if (kind == ShortFeedKind.FULL_SHORT_APP) {
                if (now - lastBlockedLaunchMs > 1000L) {
                    lastBlockedLaunchMs = now
                    launchBlockedScreen(
                        badge = "SHORT-VIDEO BLOCKER",
                        title = "$feedLabel Blocked",
                        subtitle = "Short-video feeds are blocked to protect your focus.\nStudy & long-form apps remain open.",
                        isShorts = true
                    )
                }
                wasInShortFeed = true
                return
            }

            // Hybrid apps (YouTube, Instagram, Facebook, Snapchat): exit ONLY the Shorts/Reels player!
            if (now - lastShortsBackActionMs > 450L) {
                lastShortsBackActionMs = now
                consecutiveShortsHits++
                performGlobalAction(GLOBAL_ACTION_BACK)

                if (consecutiveShortsHits >= 2 && now - lastBlockedLaunchMs > 1500L) {
                    lastBlockedLaunchMs = now
                    consecutiveShortsHits = 0
                    val studyHint = if (kind == ShortFeedKind.YOUTUBE_SHORTS) {
                        "Shorts are blocked so you can use YouTube distraction-free for study."
                    } else {
                        "Short-form Reels are disabled. Messages and regular content remain accessible."
                    }
                    launchBlockedScreen(
                        badge = "SHORT-VIDEO BLOCKER",
                        title = "$feedLabel Blocked",
                        subtitle = studyHint,
                        isShorts = true
                    )
                }
            }
            wasInShortFeed = true
            return
        }

        if (mode == "limit") {
            val limit = AppShieldConfig.getShortsDailyLimit(this)
            val currentCount = AppShieldConfig.getShortsCountToday(this)
            val isScroll = event.eventType == AccessibilityEvent.TYPE_VIEW_SCROLLED

            if (currentCount >= limit && (isScroll || !wasInShortFeed || now - lastShortsBackActionMs > 700L)) {
                lastShortsBackActionMs = now
                if (kind != ShortFeedKind.FULL_SHORT_APP) {
                    performGlobalAction(GLOBAL_ACTION_BACK)
                }
                if (now - lastBlockedLaunchMs > 1400L) {
                    lastBlockedLaunchMs = now
                    launchBlockedScreen(
                        badge = "DAILY SHORTS LIMIT",
                        title = "Limit Reached ($currentCount / $limit)",
                        subtitle = "You watched $limit short videos across your apps today.\nScrolling short videos is locked until tomorrow.",
                        isShorts = true
                    )
                }
                wasInShortFeed = true
                return
            }

            if ((!wasInShortFeed || isScroll) && (now - lastShortCountedMs > 1800L)) {
                lastShortCountedMs = now
                val updated = AppShieldConfig.incrementShortsCount(this)
                if (updated > limit) {
                    if (kind != ShortFeedKind.FULL_SHORT_APP) {
                        performGlobalAction(GLOBAL_ACTION_BACK)
                    }
                    if (now - lastBlockedLaunchMs > 1400L) {
                        lastBlockedLaunchMs = now
                        launchBlockedScreen(
                            badge = "DAILY SHORTS LIMIT",
                            title = "Limit Reached ($limit / $limit)",
                            subtitle = "You reached your daily limit of $limit short videos.\nScrolling short videos is locked until tomorrow.",
                            isShorts = true
                        )
                    }
                }
            }
            wasInShortFeed = true
        }
    }

    private fun isSettingsOrInstallerPackage(pkg: String): Boolean {
        return pkg == "com.android.settings" ||
            pkg == "com.android.packageinstaller" ||
            pkg == "com.google.android.packageinstaller" ||
            pkg == "com.miui.packageinstaller" ||
            pkg == "com.samsung.android.packageinstaller" ||
            pkg == "com.oplus.appdetail" ||
            pkg == "com.google.android.permissioncontroller" ||
            pkg == "com.android.permissioncontroller" ||
            pkg == "com.miui.securitycenter" ||
            pkg == "com.coloros.safecenter" ||
            pkg == "com.oplus.safecenter" ||
            pkg == "com.samsung.android.lool" ||
            pkg == "com.iqoo.secure" ||
            pkg == "com.vivo.permissionmanager"
    }

    private fun handleStrictSettingsTamperGuard(
        pkg: String,
        event: AccessibilityEvent?,
        fromDelayed: Boolean
    ): Boolean {
        val now = System.currentTimeMillis()
        lastTamperPkg = pkg

        if (!fromDelayed) {
            handler.removeCallbacks(delayedTamperScanRunnable)
            handler.postDelayed(delayedTamperScanRunnable, 450L)

            val isWindowSwitch = event?.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
            if (!isWindowSwitch && now - lastTamperScanMs < 140L) {
                return false
            }
        }
        lastTamperScanMs = now

        val collected = StringBuilder()
        event?.text?.forEach { t ->
            collected.append(' ').append(t.toString().lowercase())
        }
        event?.contentDescription?.let { cd ->
            collected.append(' ').append(cd.toString().lowercase())
        }

        val roots = mutableListOf<AccessibilityNodeInfo>()
        try {
            rootInActiveWindow?.let { activeRoot ->
                val activePkg = activeRoot.packageName?.toString() ?: ""
                if (activePkg == pkg || isSettingsOrInstallerPackage(activePkg)) {
                    roots.add(activeRoot)
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                for (w in windows) {
                    val r = w.root ?: continue
                    val wPkg = r.packageName?.toString() ?: ""
                    if ((wPkg == pkg || isSettingsOrInstallerPackage(wPkg)) && !roots.contains(r)) {
                        roots.add(r)
                    }
                }
            }
        } catch (_: Exception) {
        }
        if (roots.isEmpty() && collected.isEmpty()) return false

        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.addAll(roots)
        var visited = 0
        val maxNodes = 400

        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            node.text?.let {
                collected.append(' ').append(it.toString().lowercase())
            }
            node.contentDescription?.let {
                collected.append(' ').append(it.toString().lowercase())
            }
            val count = node.childCount
            for (i in 0 until count) {
                val child = node.getChild(i)
                if (child != null) queue.add(child)
            }
        }

        val text = collected.toString()
        val mentionsAzovyn =
            text.contains("knurlo") || text.contains("azovyn") || text.contains("buttonassistant")
        val isActivatingAdmin =
            text.contains("activate this device admin") || text.contains("activate device admin app")

        // 1. System / OEM uninstall dialog for Knurlo
        val isInstallerPkg = pkg.contains("packageinstaller") || pkg == "com.oplus.appdetail"
        val isInstallerForAzovyn = isInstallerPkg && mentionsAzovyn
        val isSettingsUninstallDialog = mentionsAzovyn && (
            text.contains("do you want to uninstall") ||
                text.contains("uninstall this app") ||
                text.contains("uninstall knurlo") ||
                text.contains("uninstall azovyn") ||
                text.contains("uninstall updates")
            )

        // 2. Knurlo App Info page (only the detail screen, never the All Apps list)
        val hasAppInfoActions =
            (text.contains("force stop") || text.contains("clear storage") || text.contains("clear data") || text.contains("uninstall")) &&
                (text.contains("notifications") || text.contains("permissions") || text.contains("storage") || text.contains("force stop") || text.contains("open by default"))
        val isAzovynAppInfo = mentionsAzovyn && hasAppInfoActions

        // 3. Knurlo Accessibility Service toggle / confirmation page (all OEMs)
        val isAzovynA11yDetail = !isActivatingAdmin && (
            text.contains("virtual lock/power/screenshot") ||
                (mentionsAzovyn && (
                    text.contains("use knurlo") ||
                        text.contains("knurlo shortcut") ||
                        text.contains("turn off knurlo") ||
                        text.contains("stop knurlo") ||
                        text.contains("use azovyn") ||
                        text.contains("azovyn shortcut") ||
                        text.contains("use service") ||
                        text.contains("turn off azovyn") ||
                        text.contains("stop azovyn")
                    ))
            )

        // 4. Knurlo Device Admin deactivation detail / confirm page (allow activation)
        val isAzovynAdminDeactivate = mentionsAzovyn && !isActivatingAdmin && (
            text.contains("deactivate this device admin") ||
                text.contains("deactivate device admin") ||
                text.contains("deactivate & uninstall") ||
                text.contains("deactivate and uninstall") ||
                text.contains("remove active admin") ||
                (text.contains("deactivate") && (text.contains("prevents knurlo") || text.contains("prevents azovyn")))
            )

        // 5. System Date & Time manipulation page (require 2 page-specific signals)
        val hasDateTimeHeader = text.contains("date & time") || text.contains("date and time")
        val hasAutoTimeToggle = text.contains("automatic date & time") ||
            text.contains("automatic date and time") ||
            text.contains("set time automatically") ||
            text.contains("use network-provided time") ||
            text.contains("automatic time zone") ||
            text.contains("time format") ||
            (text.contains("time zone") && text.contains("use 24-hour format"))
        val isTimeTamper =
            (hasDateTimeHeader && hasAutoTimeToggle) ||
                (text.contains("set date") && text.contains("set time"))

        val shouldBlock = isInstallerForAzovyn ||
            isSettingsUninstallDialog ||
            isAzovynAppInfo ||
            isAzovynA11yDetail ||
            isAzovynAdminDeactivate ||
            isTimeTamper

        if (shouldBlock) {
            Log.d(
                TAG,
                "StrictGuardMatch pkg=$pkg installer=$isInstallerForAzovyn appInfo=$isAzovynAppInfo a11y=$isAzovynA11yDetail admin=$isAzovynAdminDeactivate time=$isTimeTamper"
            )
            handler.removeCallbacks(delayedTamperScanRunnable)
            if (now - lastBlockedLaunchMs > 1100L) {
                lastBlockedLaunchMs = now
                val remaining = AppShieldConfig.formatRemainingTime(
                    AppShieldConfig.getStrictLockRemainingSeconds(this)
                )
                performGlobalAction(GLOBAL_ACTION_BACK)
                launchBlockedScreen(
                    badge = "STRICT FOCUS LOCK",
                    title = "Changes & Uninstall Locked",
                    subtitle = "Focus Lock is active for $remaining.\nBlocker rules, permissions, and app uninstall unlock automatically when the period completes.",
                    isShorts = false
                )
            }
            return true
        }
        return false
    }

    private fun handleBrowserWebsiteBlock(browserPkg: String): Boolean {
        val now = System.currentTimeMillis()
        if (now - lastWebsiteScanMs < 240L) return false
        lastWebsiteScanMs = now

        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        } ?: return false

        val urlText = findBrowserUrlText(root, browserPkg) ?: return false
        val matchedRule = AppShieldConfig.findMatchingBlockedWebsite(this, urlText) ?: return false

        if (now - lastBlockedLaunchMs > 1200L) {
            lastBlockedLaunchMs = now
            performGlobalAction(GLOBAL_ACTION_BACK)
            launchBlockedScreen(
                badge = "WEBSITE BLOCKER",
                title = "$matchedRule Blocked",
                subtitle = "Only $matchedRule is restricted by Knurlo.\nYour browser and all other websites remain open.",
                isShorts = false,
                browserPackage = browserPkg
            )
        }
        return true
    }

    private fun extractUrlCandidate(node: AccessibilityNodeInfo): String? {
        // Skip only while actively typing in an editable URL input so mid-keystroke isn't interrupted
        if (node.isFocused && node.isEditable) return null
        val txt = node.text?.toString()?.trim()
        if (!txt.isNullOrEmpty() && txt.contains(".") && !txt.any { it.isWhitespace() }) {
            return txt
        }
        val desc = node.contentDescription?.toString()?.trim()
        if (!desc.isNullOrEmpty() && desc.contains(".") && !desc.any { it.isWhitespace() }) {
            return desc
        }
        return null
    }

    private fun findBrowserUrlText(root: AccessibilityNodeInfo, browserPkg: String): String? {
        val directIds = listOf(
            "$browserPkg:id/url_bar",
            "$browserPkg:id/location_bar",
            "$browserPkg:id/location_bar_edit_text",
            "$browserPkg:id/mozac_browser_toolbar_url_view",
            "$browserPkg:id/url_field",
            "$browserPkg:id/omnibarTextInput",
            "$browserPkg:id/search_box_text",
            "$browserPkg:id/toolbar_url"
        )
        for (fullId in directIds) {
            try {
                val matches = root.findAccessibilityNodeInfosByViewId(fullId)
                if (!matches.isNullOrEmpty()) {
                    for (m in matches) {
                        val hit = extractUrlCandidate(m)
                        if (hit != null) return hit
                    }
                }
            } catch (_: Exception) {
            }
        }

        val urlBarTokens = listOf(
            "url_bar",
            "location_bar",
            "omnibox",
            "url_view",
            "address_bar",
            "search_box_text",
            "url_edit",
            "toolbar_url",
            "input_url",
            "mozac_browser_toolbar_url_view",
            "omnibar_text_input",
            "omnibartextinput",
            "sbrowser_url",
            "url_field"
        )
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        val maxNodes = 160

        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            val cls = node.className?.toString() ?: ""
            if (cls == "android.webkit.WebView") {
                continue
            }
            val viewId = node.viewIdResourceName?.lowercase() ?: ""
            if (viewId.isNotEmpty() && urlBarTokens.any { viewId.contains(it) }) {
                val hit = extractUrlCandidate(node)
                if (hit != null) return hit
            }
            val count = node.childCount
            for (i in 0 until count) {
                val child = node.getChild(i)
                if (child != null) {
                    queue.add(child)
                }
            }
        }
        return null
    }

    private fun hasNodeMatching(
        viewIdTokens: List<String>,
        requiredDescGroups: List<List<String>> = emptyList()
    ): Boolean {
        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        } ?: return false

        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        val maxNodes = 135
        val descFound = mutableSetOf<String>()

        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            val viewId = node.viewIdResourceName?.lowercase() ?: ""
            if (viewId.isNotEmpty()) {
                for (token in viewIdTokens) {
                    if (viewId.contains(token)) {
                        return true
                    }
                }
            }
            if (requiredDescGroups.isNotEmpty()) {
                val cd = node.contentDescription?.toString()?.lowercase()
                if (!cd.isNullOrEmpty()) {
                    for (group in requiredDescGroups) {
                        for (kw in group) {
                            if (cd.contains(kw)) descFound.add(kw)
                        }
                        if (group.all { descFound.contains(it) }) return true
                    }
                }
            }
            val count = node.childCount
            for (i in 0 until count) {
                val child = node.getChild(i)
                if (child != null) {
                    queue.add(child)
                }
            }
        }
        return false
    }

    private fun isTransientSystemOrIme(pkg: String): Boolean {
        if (pkg == "com.android.systemui") return true
        val lower = pkg.lowercase()
        return lower.contains("inputmethod") ||
            lower.contains("keyboard") ||
            lower.contains("gboard") ||
            lower.contains("swiftkey") ||
            lower.contains("honeyboard")
    }

    private fun resolveAppName(pkg: String): String {
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
            pkg.substringAfterLast('.')
        }
    }

    private fun launchBlockedScreen(
        badge: String,
        title: String,
        subtitle: String,
        isShorts: Boolean,
        browserPackage: String? = null
    ) {
        try {
            val intent = Intent(this, BlockedAppActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_NO_ANIMATION
                putExtra(BlockedAppActivity.EXTRA_BADGE, badge)
                putExtra(BlockedAppActivity.EXTRA_TITLE, title)
                putExtra(BlockedAppActivity.EXTRA_SUBTITLE, subtitle)
                putExtra(BlockedAppActivity.EXTRA_IS_SHORTS, isShorts)
                if (!browserPackage.isNullOrBlank()) {
                    putExtra(BlockedAppActivity.EXTRA_BROWSER_PACKAGE, browserPackage)
                }
            }
            startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to launch BlockedAppActivity", e)
            performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    override fun onInterrupt() {
        Log.w(TAG, "ButtonAccessibilityService interrupted")
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (instance == this) {
            instance = null
        }
        ReliabilityEngine.recordA11yDisconnected(this)
        OverlayController.onAccessibilityDisconnected(this)
        super.onDestroy()
        Log.d(TAG, "ButtonAccessibilityService destroyed")
    }

    fun lockScreen(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
        } else {
            false
        }
    }

    fun showPowerMenu(): Boolean {
        return performGlobalAction(GLOBAL_ACTION_POWER_DIALOG)
    }

    fun takeScreenshot(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            performGlobalAction(GLOBAL_ACTION_TAKE_SCREENSHOT)
        } else {
            false
        }
    }

    fun goHome(): Boolean = performGlobalAction(GLOBAL_ACTION_HOME)

    fun performBack(): Boolean = performGlobalAction(GLOBAL_ACTION_BACK)

    fun openRecents(): Boolean = performGlobalAction(GLOBAL_ACTION_RECENTS)

    fun openNotifications(): Boolean = performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS)

    fun openQuickSettings(): Boolean = performGlobalAction(GLOBAL_ACTION_QUICK_SETTINGS)
}
