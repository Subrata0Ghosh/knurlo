# Azovyn Architecture & Midnight Aurora Design System

## 1. High-Level Architecture

Azovyn uses a single-process Flutter Material 3 frontend backed by Kotlin Android services over `MethodChannel('com.minimal.buttonassistant/channel')`. All configuration and usage logic run on-device with no external network backend.

```mermaid
flowchart TD
    UI["Flutter UI (Home, Control, Focus, Tools, Settings, Setup Suite)"]
    NB["NativeBridge (lib/services/native_bridge.dart)"]
    SM["SmartModeController & AppSettings (SharedPreferences)"]
    MA["MainActivity.kt (MethodChannel Host)"]
    A11Y["ButtonAccessibilityService (Global Actions & Shields)"]
    OVL["FloatingOverlayService (Pill, Quick Pad, Extra Dim)"]
    CFG["AppShieldConfig.kt (SharedPreferences Store)"]
    WLP["WallpaperHelper & WallpaperChangeReceiver"]
    BLK["BlockedAppActivity (Fullscreen Restriction Shield)"]
    SYS["System Integrations (ModeMintWidgetProvider, QS Tiles, BootReceiver)"]

    UI --> SM
    UI --> NB
    NB <-->|"MethodChannel"| MA
    MA --> CFG
    MA --> OVL
    MA --> A11Y
    MA --> WLP
    A11Y --> CFG
    A11Y -->|"Auto-hide on UPI/Bank apps"| OVL
    A11Y -->|"App / Shorts / Website block"| BLK
    SYS --> OVL
    SYS --> WLP
    SYS --> A11Y
```

---

## 2. Theme & Visual Design System

Defined in [lib/theme/app_theme.dart](file:///c:/Users/sulat/Desktop/projects/flutter_workspace/tools_app/lib/theme/app_theme.dart) via `ModeMintColors` (`ThemeExtension<ModeMintColors>`), implementing **Midnight Aurora — Premium Control Experience** across **Dark** (default), **Light** (*Aurora Daylight*), and **System** modes persisted under `modemint_theme_mode` in `SharedPreferences`.

| Token | Dark Hex | Light Hex | Role |
| :--- | :--- | :--- | :--- |
| `background` | `#080D1B` | `#F3F7FC` | Main scaffold background |
| `secondaryBackground` | `#0D1628` | `#E9F1FA` | Secondary background / bottom navigation |
| `surface` | `#121F34` | `#FFFFFF` | Card background |
| `surfaceElevated` | `#192941` | `#E7F0FA` | Elevated surface, tiles & keycaps |
| `mint` | `#45E6B0` | `#0D9468` | Aurora Mint primary accent |
| `teal` / `cyan` | `#35DDF5` | `#0284C7` | Electric Cyan secondary accent & dial arc |
| `violet` | `#A78BFA` | `#7C3AED` | Violet highlights |
| `textPrimary` | `#F5F7FF` | `#0B1528` | Headings & primary copy |
| `textSecondary` | `#A6B3C8` | `#475A77` | Subtitles & metadata |
| `textMuted` | `#6B7B96` | `#7A8BA3` | Disabled/inactive captions |
| `border` | `#233552` | `#D7E2EF` | 1px subtle card strokes |
| `warning` | `#FFCA72` | `#B45309` | Caution & low battery badges |
| `danger` | `#FF6B79` | `#DC2626` | Errors & strict limits |

### Reusable UI Kit ([lib/widgets/modemint_components.dart](file:///c:/Users/sulat/Desktop/projects/flutter_workspace/tools_app/lib/widgets/modemint_components.dart))
- `AzovynLogo` (`ModeMintLogo` compatibility alias) — Original vector hexagon-`A`-control-node `CustomPainter` emblem.
- `ModeMintAppBar` — Unified top bar with optional logo, subtitle tagline, and top-right actions.
- `DashboardCard` — 18px rounded surface card with subtle slate border.
- `FeatureStatusCard` — Card with icon container, uppercase status badge (`ACTIVE`, `PAY SAFE`, `OFF`), and trailing control.
- `FeatureGridTile` — Compact 2×3 dashboard tile with optional accent highlight border.
- `GradientRingProgress` — Custom `CustomPainter` sweep-gradient circular progress ring (`mint → teal → violet`).
- `GradientPillButton` — Full-width gradient pill CTA (`Continue`, `Start Focus`, `Pause Focus`).
- `ModeCard` — Smart Mode selector card with active halo border and checkmark badge.
- `PermissionStatusCard` — Displays permission name, dependent feature, rationale, grant state, and action button.
- `ConfirmationBottomSheet` — Scroll-safe modal disclosure sheet with affirmative consent CTA.

---

## 3. Native Protection & Blocking Engines

### 3.1 Payment & Banking Shield (`ButtonAccessibilityService` + `AppShieldConfig`)
Runs at **highest priority** in `onAccessibilityEvent`:
1. Checks `AppShieldConfig.isPaymentApp(context, pkg)` against `DEFAULT_PAYMENT_PACKAGES` (PhonePe, Paytm, GPay, BHIM, HDFC/SBI/ICICI/Axis/Kotak, etc.), `KEY_PAYMENT_CUSTOM_APPS`, and lowercase package hints (`phonepe`, `paytm`, `npci`, `paisa`, `bhim`).
2. When a payment app opens:
   - Calls `FloatingOverlayService.instance?.setPaymentShieldActive(true, pkg)` (if `payment_auto_hide_overlay` is true) so floating overlay windows detach cleanly without triggering Android tapjacking/overlay security blocks.
   - Optionally calls `disableSelf()` and posts a 1-tap restore notification via `QuickNotificationManager` (if `payment_auto_pause_a11y` is true on API 24+).
3. Manual override: `pauseForPayment(minutes = 5)` sets `payment_paused_until_ms` and temporarily suspends overlays with a resume timer notification.
4. Payment apps **skip** all App Blocker, Website Blocker, and Short-Video checks and are never inspected.

### 3.2 All-App Short-Video & Reels Guard
Inspects active view IDs (up to 90 BFS nodes) only inside non-payment apps:
- **Hybrid Apps** (allows long videos/DMs while exiting only short feeds):
  - **YouTube / ReVanced / Vanced**: detects `reel_recycler`, `reel_watch_player`, `reel_player_page`, `shorts_player`.
  - **Instagram**: detects `clips_viewer`, `clips_video_container`, `clips_media_container`, `clips_ufi`, `clips_author_info`.
  - **Facebook**: detects `fb_shorts`, `reels_viewer`, `short_form_video`, `reels_player`.
  - **Snapchat**: detects `spotlight_`, `spotlight_opera`, `spotlight_player`.
- **Dedicated Short Apps** (full-screen block): TikTok, Moj, Josh, ShareChat, Chingari, Hipi, Tiki, Roposo, and user-picked `shorts_custom_apps`.
- **Modes**: `off`, `block` (exits Shorts/Reels via `GLOBAL_ACTION_BACK` and launches `BlockedAppActivity` on repeated attempts), or `limit` (increments daily counter `yt_shorts_count_today`, locks scrolling once `yt_shorts_daily_limit` is reached, resets daily by date key `yt_shorts_date`).

### 3.3 Specific Website Blocker
Runs only when foreground package matches `AppShieldConfig.isBrowserPackage(pkg)` (Chrome, Brave, Edge, Firefox/Focus, Samsung Internet, Opera/Mini/GX, DuckDuckGo, Vivaldi, Kiwi, UC, Mi Browser, ColorOS/HeyTap browsers) and `isWebsiteBlockerCurrentlyActive` is true:
- **URL-Bar Lookup**: Throttled at 240ms (`findBrowserUrlText`), scans up to 70 BFS nodes for browser address-bar view IDs (`url_bar`, `location_bar`, `omnibox`, `url_view`, `address_bar`, `search_box_text`, `url_edit`, `toolbar_url`, `input_url`).
- **Typing Protection**: Skips any URL-bar node that currently has input focus (`!node.isFocused`) so users aren't interrupted mid-keystroke.
- **Exact Normalization & Matching**:
  - `normalizeWebsiteRule` strips `http://`, `https://`, leading `www.`, `#fragments`, `?query`, and trailing `/`.
  - Domain rules (`instagram.com`) match `host == ruleHost || host.endsWith(".$ruleHost")`.
  - Path-specific rules (`youtube.com/shorts`, `reddit.com/r/all`) require both host match and matching path prefix so the rest of the site stays accessible.
- **Enforcement**: Calls `performGlobalAction(GLOBAL_ACTION_BACK)` and launches `BlockedAppActivity` with badge `"WEBSITE BLOCKER"`.
- **Timing**: Runs 24/7 whenever enabled (`website_blocker_enabled = true`), or optionally follows App Blocker schedules when `website_blocker_follow_schedule = true`.

### 3.4 Scheduled App Blocker
Checks `KEY_BLOCKER_PACKAGES` against `KEY_BLOCKER_STRICT_NOW` or active schedule entries (`KEY_BLOCKER_SCHEDULES`) matching ISO weekday (`1 = Mon .. 7 = Sun`) and `startMinutes..endMinutes` (supporting both same-day and overnight spans via `findActiveScheduleLabel`).

---

## 4. Persistent Preference Keys Preserved

All shared preferences live in Android's `FloatingOverlayService.PREFS_NAME` / Flutter's `SharedPreferences`:
- **Overlay**: `service_enabled`, `hide_in_landscape`, `auto_dock_idle`, `dock_opacity`, `active_opacity`, `pill_size`, `pill_position`, `nav_bottom_margin_dp`, `edge_y_percent`, `double_tap_lock`, `swipe_volume`, `haptic_feedback`, `notification_enabled`, `control_pad_*`
- **Payment Shield**: `payment_auto_hide_overlay`, `payment_auto_pause_a11y`, `payment_custom_apps`, `payment_paused_until_ms`
- **App / Shorts / Website Blockers**: `blocker_enabled`, `blocker_strict_now`, `blocker_packages`, `blocker_schedules`, `website_blocker_enabled`, `website_blocker_follow_schedule`, `blocked_websites`, `yt_shorts_*`, `shorts_target_*`, `shorts_custom_apps`
- **UI & Modes**: `modemint_theme_mode`, `modemint_active_mode`, `modemint_custom_mode_config`, `modemint_favorite_actions`, `modemint_recent_tools`, `modemint_a11y_disclosure_accepted`, `modemint_onboarding_done`, `focus_stats_date`, `focus_minutes_today`, `focus_sessions_today`
