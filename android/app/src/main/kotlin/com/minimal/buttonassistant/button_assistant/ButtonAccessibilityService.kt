package com.minimal.buttonassistant.button_assistant

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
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
    private var lastBlockedLaunchMs: Long = 0L
    private var lastWebsiteScanMs: Long = 0L

    // Short-Video tracking state
    private var wasInShortFeed = false
    private var lastShortFeedPkg: String = ""
    private var lastShortCountedMs: Long = 0L
    private var lastShortsBackActionMs: Long = 0L
    private var consecutiveShortsHits = 0

    private val restoreOverlayRunnable = Runnable {
        isInPaymentApp = false
        FloatingOverlayService.instance?.setPaymentShieldActive(false, null)
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        QuickNotificationManager.cancelReenableAccessibilityPrompt(this)
        Log.d(TAG, "ButtonAccessibilityService connected and ready")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val pkg = event.packageName?.toString() ?: return

        if (isTransientSystemOrIme(pkg)) {
            return
        }

        // 1. PAYMENT & BANKING SHIELD (Highest Priority)
        if (AppShieldConfig.isPaymentApp(this, pkg)) {
            handler.removeCallbacks(restoreOverlayRunnable)
            lastNonTransientPackage = pkg
            if (!isInPaymentApp) {
                isInPaymentApp = true
                val autoHide = AppShieldConfig.prefs(this)
                    .getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_HIDE, true)
                if (autoHide) {
                    FloatingOverlayService.instance?.setPaymentShieldActive(true, pkg)
                }

                val autoPauseA11y = AppShieldConfig.prefs(this)
                    .getBoolean(AppShieldConfig.KEY_PAYMENT_AUTO_PAUSE_A11Y, false)
                if (autoPauseA11y && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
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

        if (pkg != packageName) {
            lastNonTransientPackage = pkg
        }

        // 2. SCHEDULED APP BLOCKER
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
        }

        // 3. WEBSITE BLOCKER (Only specific specified websites in mobile browsers)
        if ((event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) &&
            AppShieldConfig.isBrowserPackage(pkg) &&
            AppShieldConfig.isWebsiteBlockerCurrentlyActive(this)
        ) {
            if (handleBrowserWebsiteBlock()) {
                return
            }
        }

        // 4. ALL-APP SHORT-VIDEO BLOCKER & DAILY LIMIT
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
                } else if (hasNodeMatching(listOf("reel_recycler", "reel_watch_player", "reel_player_page", "shorts_player"))) {
                    Pair(ShortFeedKind.YOUTUBE_SHORTS, "YouTube Shorts")
                } else {
                    Pair(ShortFeedKind.NONE, "")
                }
            }
            AppShieldConfig.INSTAGRAM_PACKAGES.contains(pkg) -> {
                if (!p.getBoolean(AppShieldConfig.KEY_SHORTS_INSTAGRAM, true)) {
                    Pair(ShortFeedKind.NONE, "")
                } else if (hasNodeMatching(listOf("clips_viewer", "clips_video_container", "clips_media_container", "clips_ufi", "clips_author_info"))) {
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

    private fun handleBrowserWebsiteBlock(): Boolean {
        val now = System.currentTimeMillis()
        if (now - lastWebsiteScanMs < 240L) return false
        lastWebsiteScanMs = now

        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        } ?: return false

        val urlText = findBrowserUrlText(root) ?: return false
        val matchedRule = AppShieldConfig.findMatchingBlockedWebsite(this, urlText) ?: return false

        if (now - lastBlockedLaunchMs > 1200L) {
            lastBlockedLaunchMs = now
            performGlobalAction(GLOBAL_ACTION_BACK)
            launchBlockedScreen(
                badge = "WEBSITE BLOCKER",
                title = "$matchedRule Blocked",
                subtitle = "This specific website is restricted by ModeMint.\nOther websites and study browsing remain accessible.",
                isShorts = false
            )
        }
        return true
    }

    private fun findBrowserUrlText(root: AccessibilityNodeInfo): String? {
        val urlBarTokens = listOf(
            "url_bar",
            "location_bar",
            "omnibox",
            "url_view",
            "address_bar",
            "search_box_text",
            "url_edit",
            "toolbar_url",
            "input_url"
        )
        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        val maxNodes = 70

        while (queue.isNotEmpty() && visited < maxNodes) {
            val node = queue.removeFirst()
            visited++
            val viewId = node.viewIdResourceName?.lowercase() ?: ""
            if (viewId.isNotEmpty() && urlBarTokens.any { viewId.contains(it) }) {
                // Skip if user is actively typing inside the URL bar so mid-keystroke isn't interrupted
                if (!node.isFocused) {
                    val txt = node.text?.toString()?.trim()
                    if (!txt.isNullOrEmpty() && txt.contains(".") && !txt.any { it.isWhitespace() }) {
                        return txt
                    }
                    val desc = node.contentDescription?.toString()?.trim()
                    if (!desc.isNullOrEmpty() && desc.contains(".") && !desc.any { it.isWhitespace() }) {
                        return desc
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
        return null
    }

    private fun hasNodeMatching(viewIdTokens: List<String>): Boolean {
        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        } ?: return false

        val queue = ArrayDeque<AccessibilityNodeInfo>()
        queue.add(root)
        var visited = 0
        val maxNodes = 90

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
        isShorts: Boolean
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

    fun volumeUp(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(16)
        } else {
            false
        }
    }

    fun volumeDown(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(17)
        } else {
            false
        }
    }

    fun volumeMute(): Boolean {
        return if (Build.VERSION.SDK_INT >= 34) {
            performGlobalAction(18)
        } else {
            false
        }
    }
}
