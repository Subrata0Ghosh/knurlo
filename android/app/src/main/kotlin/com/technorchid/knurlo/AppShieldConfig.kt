package com.technorchid.knurlo

import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Shared configuration store for:
 * 1. Payment & Banking Shield (auto-hiding overlays & optional accessibility pause for PhonePe/Paytm/UPI)
 * 2. Scheduled App Blocker (user-selected apps + time periods + days of week)
 * 3. All-App Short-Video Blocker & Daily Scroll Limit (YouTube Shorts, Instagram Reels, FB Reels, Spotlight, & Short Apps)
 */
object AppShieldConfig {
    const val KEY_PAYMENT_AUTO_HIDE = "payment_auto_hide_overlay"
    const val KEY_PAYMENT_AUTO_PAUSE_A11Y = "payment_auto_pause_a11y"
    const val KEY_PAYMENT_CUSTOM_APPS = "payment_custom_apps"
    const val KEY_PAYMENT_PAUSED_UNTIL = "payment_paused_until_ms"

    const val KEY_BLOCKER_ENABLED = "blocker_enabled"
    const val KEY_BLOCKER_STRICT_NOW = "blocker_strict_now"
    const val KEY_BLOCKER_PACKAGES = "blocker_packages"
    const val KEY_BLOCKER_SCHEDULES = "blocker_schedules"
    const val KEY_APP_DAILY_LIMITS_JSON = "blocker_app_daily_limits_json"

    const val KEY_WEB_BLOCKER_ENABLED = "website_blocker_enabled"
    const val KEY_WEB_BLOCKER_FOLLOW_SCHEDULE = "website_blocker_follow_schedule"
    const val KEY_BLOCKED_WEBSITES = "blocked_websites"

    const val KEY_STRICT_LOCK_UNTIL_MS = "strict_focus_lock_until_ms"
    const val KEY_STRICT_LOCK_BLOCK_UNINSTALL = "strict_focus_lock_block_uninstall"

    const val KEY_SHORTS_MODE = "yt_shorts_mode" // "off", "block", "limit"
    const val KEY_SHORTS_DAILY_LIMIT = "yt_shorts_daily_limit"
    const val KEY_SHORTS_DATE = "yt_shorts_date"
    const val KEY_SHORTS_COUNT_TODAY = "yt_shorts_count_today"
    const val KEY_SHORTS_SECONDS_TODAY = "yt_shorts_seconds_today"

    // Granular Short-Video Guard targets
    const val KEY_SHORTS_YOUTUBE = "shorts_target_youtube"
    const val KEY_SHORTS_INSTAGRAM = "shorts_target_instagram"
    const val KEY_SHORTS_FACEBOOK = "shorts_target_facebook"
    const val KEY_SHORTS_SNAPCHAT = "shorts_target_snapchat"
    const val KEY_SHORTS_DEDICATED = "shorts_target_dedicated"
    const val KEY_SHORTS_CUSTOM_APPS = "shorts_custom_apps"

    val DEFAULT_PAYMENT_PACKAGES = setOf(
        "com.phonepe.app",
        "com.phonepe.app.business",
        "net.one97.paytm",
        "com.paytmmall",
        "com.paytm.business",
        "com.google.android.apps.nbu.paisa.user",
        "in.org.npci.upiapp",
        "com.dreamplug.androidapp",
        "com.mobikwik_new",
        "com.freecharge.android",
        "in.amazon.mShop.android.shopping",
        "com.sbi.lotusintouch",
        "com.sbi.SBIFreedomPlus",
        "com.snapwork.hdfc",
        "com.csam.icici.bank.imobile",
        "com.axis.mobile",
        "com.msf.kbank.mobile",
        "com.rblbank.mobank",
        "com.indusind.mobile",
        "com.unionbank.ecommerce.mobile.android",
        "com.canarabank.mobility",
        "com.bob.uconnect",
        "com.ionicframework.indusmobile",
        "com.fss.pnbpsp",
        "com.paypal.android.p2pmobile",
        "com.bajajfinserv.app",
        "com.naviapp"
    )

    val YOUTUBE_PACKAGES = setOf(
        "com.google.android.youtube",
        "app.revanced.android.youtube",
        "com.vanced.android.youtube"
    )

    val INSTAGRAM_PACKAGES = setOf(
        "com.instagram.android",
        "com.instagram.lite"
    )

    val FACEBOOK_PACKAGES = setOf(
        "com.facebook.katana",
        "com.facebook.lite"
    )

    val SNAPCHAT_PACKAGES = setOf(
        "com.snapchat.android"
    )

    val DEDICATED_SHORT_VIDEO_PACKAGES = setOf(
        "com.zhiliaoapp.musically",
        "com.ss.android.ugc.trill",
        "in.mohalla.video", // Moj
        "com.eterno.shortvideos", // Josh
        "in.mohalla.sharechat",
        "io.chingari.app",
        "com.zee5.hipi",
        "com.next.innovation.takatak",
        "com.roposo.android",
        "app.buzz.share"
    )

    val SOCIAL_PACKAGE_HINTS = setOf(
        "com.instagram.android",
        "com.facebook.katana",
        "com.facebook.orca",
        "com.facebook.lite",
        "com.twitter.android",
        "com.zhiliaoapp.musically",
        "com.ss.android.ugc.trill",
        "com.snapchat.android",
        "com.reddit.frontpage",
        "com.instagram.barcelona",
        "com.pinterest",
        "com.google.android.youtube",
        "com.whatsapp",
        "com.whatsapp.w4b",
        "org.telegram.messenger",
        "com.discord",
        "in.mohalla.sharechat",
        "in.mohalla.video",
        "com.eterno.shortvideos",
        "com.linkedin.android"
    )

    val SYSTEM_SAFE_PACKAGES = setOf(
        "com.android.systemui",
        "com.android.settings",
        "com.android.dialer",
        "com.google.android.dialer",
        "com.android.phone",
        "com.android.incallui",
        "com.google.android.packageinstaller",
        "com.android.permissioncontroller"
    )

    val BROWSER_PACKAGES = setOf(
        "com.android.browser",
        "com.android.chrome",
        "com.chrome.beta",
        "com.chrome.dev",
        "com.chrome.canary",
        "com.brave.browser",
        "com.microsoft.emmx",
        "org.mozilla.firefox",
        "org.mozilla.fenix",
        "org.mozilla.focus",
        "com.sec.android.app.sbrowser",
        "com.sec.android.app.sbrowser.beta",
        "com.opera.browser",
        "com.opera.mini.native",
        "com.opera.gx",
        "com.duckduckgo.mobile.android",
        "com.vivaldi.browser",
        "com.kiwibrowser.browser",
        "org.cromite.cromite",
        "com.yandex.browser",
        "com.ecosia.android",
        "com.UCMobile.intl",
        "com.mi.globalbrowser",
        "com.heytap.browser",
        "com.coloros.browser"
    )

    fun isBrowserPackage(packageName: String): Boolean {
        if (packageName.isBlank()) return false
        if (BROWSER_PACKAGES.contains(packageName)) return true
        val lower = packageName.lowercase(Locale.US)
        return lower.contains("browser") ||
            lower.contains("chrome") ||
            lower.contains("firefox") ||
            lower.contains("fenix") ||
            lower.contains("opera") ||
            lower.contains("duckduckgo") ||
            lower.contains("vivaldi")
    }

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(FloatingOverlayService.PREFS_NAME, Context.MODE_PRIVATE)

    fun isPaymentApp(context: Context, packageName: String): Boolean {
        if (packageName.isBlank()) return false
        if (DEFAULT_PAYMENT_PACKAGES.contains(packageName)) return true
        return try {
            val customSet = prefs(context).getStringSet(KEY_PAYMENT_CUSTOM_APPS, emptySet()) ?: emptySet()
            if (customSet.contains(packageName)) return true
            val lower = packageName.lowercase(Locale.US)
            lower.contains("phonepe") ||
                lower.contains("paytm") ||
                lower.contains("npci") ||
                lower.contains("paisa") ||
                lower.contains("bhim")
        } catch (_: Exception) {
            false
        }
    }

    fun isManualPaymentPauseActive(context: Context): Boolean {
        val until = prefs(context).getLong(KEY_PAYMENT_PAUSED_UNTIL, 0L)
        return System.currentTimeMillis() < until
    }

    fun getBlockedPackages(context: Context): Set<String> {
        return try {
            prefs(context).getStringSet(KEY_BLOCKER_PACKAGES, emptySet()) ?: emptySet()
        } catch (_: Exception) {
            emptySet()
        }
    }

    data class BlockSchedule(
        val id: String,
        val name: String,
        val startMinutes: Int,
        val endMinutes: Int,
        val days: List<Int>,
        val enabled: Boolean
    )

    fun getSchedules(context: Context): List<BlockSchedule> {
        val raw = prefs(context).getString(KEY_BLOCKER_SCHEDULES, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            val list = mutableListOf<BlockSchedule>()
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val daysArr = obj.optJSONArray("days")
                val days = mutableListOf<Int>()
                if (daysArr != null) {
                    for (j in 0 until daysArr.length()) {
                        days.add(daysArr.getInt(j))
                    }
                }
                list.add(
                    BlockSchedule(
                        id = obj.optString("id", "$i"),
                        name = obj.optString("name", "Focus Block"),
                        startMinutes = obj.optInt("startMinutes", 9 * 60),
                        endMinutes = obj.optInt("endMinutes", 17 * 60),
                        days = if (days.isEmpty()) listOf(1, 2, 3, 4, 5, 6, 7) else days,
                        enabled = obj.optBoolean("enabled", true)
                    )
                )
            }
            list
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun getActiveBlockReason(context: Context, packageName: String): String? {
        if (packageName == context.packageName) return null
        if (SYSTEM_SAFE_PACKAGES.contains(packageName)) return null
        if (isPaymentApp(context, packageName)) return null

        val p = prefs(context)
        if (!p.getBoolean(KEY_BLOCKER_ENABLED, false)) return null
        val blocked = getBlockedPackages(context)
        if (!blocked.contains(packageName)) return null

        if (p.getBoolean(KEY_BLOCKER_STRICT_NOW, false)) {
            return "Always-On Strict Block"
        }

        return findActiveScheduleLabel(context)
    }

    fun findActiveScheduleLabel(context: Context): String? {
        val cal = Calendar.getInstance()
        val nowMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        val calDay = cal.get(Calendar.DAY_OF_WEEK)
        val isoDay = if (calDay == Calendar.SUNDAY) 7 else calDay - 1

        val schedules = getSchedules(context)
        for (s in schedules) {
            if (!s.enabled) continue
            if (s.startMinutes == s.endMinutes) {
                if (s.days.contains(isoDay)) {
                    return "${s.name} (All Day)"
                }
                continue
            }
            if (s.startMinutes < s.endMinutes) {
                if (s.days.contains(isoDay) && nowMinutes in s.startMinutes until s.endMinutes) {
                    return "${s.name} (${formatMinutes(s.startMinutes)} – ${formatMinutes(s.endMinutes)})"
                }
            } else {
                val yesterdayIso = if (isoDay == 1) 7 else isoDay - 1
                val inEveningPart = s.days.contains(isoDay) && nowMinutes >= s.startMinutes
                val inMorningPart = s.days.contains(yesterdayIso) && nowMinutes < s.endMinutes
                if (inEveningPart || inMorningPart) {
                    return "${s.name} (${formatMinutes(s.startMinutes)} – ${formatMinutes(s.endMinutes)})"
                }
            }
        }
        return null
    }

    fun getBlockedWebsites(context: Context): Set<String> {
        return try {
            val raw = prefs(context).getStringSet(KEY_BLOCKED_WEBSITES, emptySet()) ?: emptySet()
            raw.mapNotNull {
                val norm = normalizeWebsiteRule(it)
                if (norm.isNotEmpty()) norm else null
            }.toSet()
        } catch (_: Exception) {
            emptySet()
        }
    }

    fun isWebsiteBlockerCurrentlyActive(context: Context): Boolean {
        val p = prefs(context)
        if (!p.getBoolean(KEY_WEB_BLOCKER_ENABLED, false)) return false
        if (getBlockedWebsites(context).isEmpty()) return false
        if (p.getBoolean(KEY_WEB_BLOCKER_FOLLOW_SCHEDULE, false)) {
            return p.getBoolean(KEY_BLOCKER_STRICT_NOW, false) || findActiveScheduleLabel(context) != null
        }
        return true
    }

    fun normalizeWebsiteRule(raw: String): String {
        var s = raw.trim().lowercase(Locale.US)
        if (s.isEmpty() || s.contains(" ")) return ""
        if (s.startsWith("http://")) s = s.removePrefix("http://")
        if (s.startsWith("https://")) s = s.removePrefix("https://")
        if (s.startsWith("www.")) s = s.removePrefix("www.")
        s = s.substringBefore('#').substringBefore('?')
        while (s.endsWith("/")) {
            s = s.dropLast(1)
        }
        if (!s.contains(".")) return ""
        return s
    }

    private fun extractHostAndPath(candidate: String): Pair<String, String>? {
        var s = candidate.trim().lowercase(Locale.US)
        if (s.isEmpty() || s.any { it.isWhitespace() }) return null
        if (s.startsWith("about:") || s.startsWith("chrome:") || s.startsWith("javascript:") || s.startsWith("data:")) {
            return null
        }
        if (s.startsWith("http://")) s = s.removePrefix("http://")
        if (s.startsWith("https://")) s = s.removePrefix("https://")
        val withoutQuery = s.substringBefore('#').substringBefore('?')
        val slashIdx = withoutQuery.indexOf('/')
        val hostRaw = if (slashIdx >= 0) withoutQuery.substring(0, slashIdx) else withoutQuery
        val pathRaw = if (slashIdx >= 0) withoutQuery.substring(slashIdx) else ""
        val host = hostRaw.substringBefore(':').removePrefix("www.")
        if (!host.contains(".") || host.startsWith(".") || host.endsWith(".")) return null
        return Pair(host, pathRaw)
    }

    fun findMatchingBlockedWebsite(context: Context, candidateUrl: String): String? {
        val parsed = extractHostAndPath(candidateUrl) ?: return null
        val candHost = parsed.first
        val candPath = parsed.second
        val rules = getBlockedWebsites(context)
        if (rules.isEmpty()) return null

        for (rule in rules) {
            val slashIdx = rule.indexOf('/')
            val ruleHost = if (slashIdx >= 0) rule.substring(0, slashIdx) else rule
            val rulePath = if (slashIdx >= 0) rule.substring(slashIdx) else ""
            val hostMatches = candHost == ruleHost || candHost.endsWith(".$ruleHost")
            if (!hostMatches) continue

            if (rulePath.isEmpty()) {
                return rule
            }
            if (candPath == rulePath || candPath.startsWith("$rulePath/") || candPath.startsWith("$rulePath?")) {
                return rule
            }
        }
        return null
    }

    fun formatMinutes(totalMins: Int): String {
        val h = (totalMins / 60) % 24
        val m = totalMins % 60
        return String.format(Locale.US, "%02d:%02d", h, m)
    }

    private fun todayKey(): String {
        return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    }

    fun ensureShortsDateCurrent(context: Context) {
        val p = prefs(context)
        val today = todayKey()
        if (p.getString(KEY_SHORTS_DATE, "") != today) {
            p.edit()
                .putString(KEY_SHORTS_DATE, today)
                .putInt(KEY_SHORTS_COUNT_TODAY, 0)
                .putInt(KEY_SHORTS_SECONDS_TODAY, 0)
                .apply()
        }
    }

    fun getShortsMode(context: Context): String {
        return prefs(context).getString(KEY_SHORTS_MODE, "off") ?: "off"
    }

    fun getShortsDailyLimit(context: Context): Int {
        return prefs(context).getInt(KEY_SHORTS_DAILY_LIMIT, 10).coerceAtLeast(1)
    }

    fun getShortsCountToday(context: Context): Int {
        ensureShortsDateCurrent(context)
        return prefs(context).getInt(KEY_SHORTS_COUNT_TODAY, 0)
    }

    fun incrementShortsCount(context: Context): Int {
        ensureShortsDateCurrent(context)
        val p = prefs(context)
        val next = p.getInt(KEY_SHORTS_COUNT_TODAY, 0) + 1
        p.edit().putInt(KEY_SHORTS_COUNT_TODAY, next).apply()
        return next
    }

    fun getShortsCustomApps(context: Context): Set<String> {
        return try {
            prefs(context).getStringSet(KEY_SHORTS_CUSTOM_APPS, emptySet()) ?: emptySet()
        } catch (_: Exception) {
            emptySet()
        }
    }

    fun getStrictLockUntilMs(context: Context): Long {
        return prefs(context).getLong(KEY_STRICT_LOCK_UNTIL_MS, 0L)
    }

    fun isStrictLockActive(context: Context): Boolean {
        return System.currentTimeMillis() < getStrictLockUntilMs(context)
    }

    fun getStrictLockRemainingSeconds(context: Context): Int {
        val diff = getStrictLockUntilMs(context) - System.currentTimeMillis()
        return if (diff <= 0L) 0 else ((diff + 999L) / 1000L).toInt()
    }

    fun isStrictBlockUninstallEnabled(context: Context): Boolean {
        return prefs(context).getBoolean(KEY_STRICT_LOCK_BLOCK_UNINSTALL, true)
    }

    /**
     * Activates or extends Strict Focus Lock until [durationMinutes] from now.
     * Never shortens an already active lock window.
     */
    fun activateStrictLock(context: Context, durationMinutes: Int, blockUninstall: Boolean): Long {
        val clampedMins = durationMinutes.coerceIn(1, 10080) // up to 7 days
        val proposedUntil = System.currentTimeMillis() + clampedMins * 60_000L
        val currentUntil = getStrictLockUntilMs(context)
        val effectiveUntil = if (isStrictLockActive(context)) {
            maxOf(currentUntil, proposedUntil)
        } else {
            proposedUntil
        }
        val effectiveBlockUninstall = if (isStrictLockActive(context)) {
            isStrictBlockUninstallEnabled(context) || blockUninstall
        } else {
            blockUninstall
        }
        prefs(context).edit()
            .putLong(KEY_STRICT_LOCK_UNTIL_MS, effectiveUntil)
            .putBoolean(KEY_STRICT_LOCK_BLOCK_UNINSTALL, effectiveBlockUninstall)
            .apply()
        return effectiveUntil
    }

    fun formatRemainingTime(seconds: Int): String {
        if (seconds <= 0) return "0m"
        val h = seconds / 3600
        val m = (seconds % 3600) / 60
        val s = seconds % 60
        return when {
            h > 0 -> "${h}h ${m}m"
            m > 0 -> "${m}m ${s}s"
            else -> "${s}s"
        }
    }

    // --- Per-App Daily Time Limits ---
    fun getAppDailyLimits(context: Context): Map<String, Int> {
        val raw = prefs(context).getString(KEY_APP_DAILY_LIMITS_JSON, null) ?: return emptyMap()
        return try {
            val obj = JSONObject(raw)
            val map = mutableMapOf<String, Int>()
            for (key in obj.keys()) {
                val mins = obj.optInt(key, 0)
                if (key.isNotBlank() && mins > 0) {
                    map[key] = mins.coerceIn(1, 1440)
                }
            }
            map
        } catch (_: Exception) {
            emptyMap()
        }
    }

    fun saveAppDailyLimits(context: Context, requested: Map<String, Int>) {
        val locked = isStrictLockActive(context)
        val existing = if (locked) getAppDailyLimits(context) else emptyMap()
        val merged = mutableMapOf<String, Int>()

        for ((pkg, mins) in requested) {
            if (pkg.isNotBlank() && mins > 0) {
                merged[pkg] = mins.coerceIn(1, 1440)
            }
        }
        if (locked) {
            for ((pkg, prevMins) in existing) {
                val reqMins = merged[pkg]
                // Never remove or raise a limit while Strict Focus Lock is active.
                merged[pkg] = if (reqMins != null) minOf(prevMins, reqMins) else prevMins
            }
        }

        val obj = JSONObject()
        for ((pkg, mins) in merged) {
            obj.put(pkg, mins)
        }
        prefs(context).edit().putString(KEY_APP_DAILY_LIMITS_JSON, obj.toString()).apply()
    }

    fun getTodayPackageUsageMinutes(context: Context, packageName: String): Int {
        if (packageName.isBlank()) return 0
        return try {
            val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val cal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val start = cal.timeInMillis
            val end = System.currentTimeMillis()
            val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, end)
            var totalMs = 0L
            for (st in stats) {
                if (st.packageName == packageName && st.lastTimeUsed >= start) {
                    totalMs += st.totalTimeInForeground
                }
            }
            (totalMs / 60_000L).toInt()
        } catch (_: Exception) {
            0
        }
    }

    /**
     * Returns (usedMinutes, limitMinutes) if [packageName] has exceeded its configured
     * daily time budget today, or null if within budget / not limited.
     */
    fun checkExceededDailyAppLimit(context: Context, packageName: String): Pair<Int, Int>? {
        if (packageName == context.packageName ||
            SYSTEM_SAFE_PACKAGES.contains(packageName) ||
            isPaymentApp(context, packageName)
        ) {
            return null
        }
        val limits = getAppDailyLimits(context)
        val limitMins = limits[packageName] ?: return null
        val usedMins = getTodayPackageUsageMinutes(context, packageName)
        return if (usedMins >= limitMins) Pair(usedMins, limitMins) else null
    }
}
