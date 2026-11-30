# Azovyn

**One app. More control.**

Azovyn is an all-in-one Android utility application built with **Flutter (Material 3)** under the **Midnight Aurora** design system and **native Kotlin Android services**. It combines virtual hardware buttons, a floating assistant pill, payment-app privacy shielding, study-safe short-video blocking, specific website blocking, scheduled app blocking, Pomodoro focus tools, automatic wallpapers, battery diagnostics, and digital wellbeing—running 100% locally on-device.

---

## Table of Contents

- [Core Features](#core-features)
- [Navigation & Screens](#navigation--screens)
- [Permissions & On-Device Privacy](#permissions--on-device-privacy)
- [Project Structure](#project-structure)
- [Getting Started & Build Commands](#getting-started--build-commands)
- [Testing & Verification](#testing--verification)
- [Technical Documentation](#technical-documentation)

---

## Core Features

### 1. Device Controls & Floating Assistant
- **Virtual Hardware Keys**: Lock Screen (`GLOBAL_ACTION_LOCK_SCREEN`), Power Menu (`GLOBAL_ACTION_POWER_DIALOG`), Screenshot (`GLOBAL_ACTION_TAKE_SCREENSHOT`), and Media Volume controls without needing root access.
- **Customizable Floating Pill**: Dock along **Left Edge**, **Right Edge**, or mobile **Navigation Bar** (`nav_left`, `nav_center`, `nav_right`) with configurable vertical height, bottom dp margin, pill size (`S` / `M` / `L`), and active/docked opacity.
- **Smart Gestures & Behavior**: Single tap for Quick Pad Menu, double-tap to lock, swipe to adjust volume, haptic feedback, idle edge docking, and automatic hiding in landscape fullscreen games/videos.

### 2. Payment Shield (UPI & Banking Privacy)
- Detects UPI & banking applications (PhonePe, Paytm, Google Pay, BHIM, Amazon Pay, and major Indian/global banks plus user-selected custom apps) via `AppShieldConfig.isPaymentApp`.
- **Auto-Hide Overlays**: Automatically detaches the floating pill and Extra Dim overlay whenever a protected payment/banking app comes to the foreground.
- **Optional Accessibility Auto-Pause & 1-Tap Pay Safe (5m)**: Can post a 1-tap restore notification or pause protections cleanly for 5 minutes from the UI or persistent notification.

### 3. Focus, Short-Video Guard, Website & App Blockers
- **Short-Video & Reels Guard**: Blocks or sets a daily view limit across YouTube Shorts, Instagram Reels, Facebook Reels, Snapchat Spotlight, TikTok/Moj/Josh, and custom short-video apps—keeping long-form study videos and regular chats usable.
- **Website Blocker (Specific Sites Only)**: Inspects browser address bars locally across Chrome, Brave, Edge, Firefox/Focus, Samsung Internet, Opera/Mini/GX, DuckDuckGo, Vivaldi, Kiwi, UC Browser, Mi Browser, and Oppo/ColorOS browsers to block only specified domains (`instagram.com`, `x.com`) or specific paths (`youtube.com/shorts`). Can enforce **24/7** or follow **App Blocker schedules**.
- **Scheduled App Blocker**: Restricts chosen distracting apps across weekday rules (`Mon–Sun`), time windows (including overnight windows), or immediate strict mode, displaying `BlockedAppActivity`.
- **Focus Timer & Digital Wellbeing**: Pomodoro timer with gradient circular progress (`25m` / `50m` / `15m` / `10m` / custom), session tagging, Keep Screen Awake option, 4-4-4 Box Breathing, daily goal tracker, unlock counter, and 7-day screen-time bar chart.

### 4. Smart Modes
Six pre-built or customizable profiles (`Study`, `Work`, `Sleep`, `Travel`, `Payment`, `Custom`) wired exclusively to real Android capabilities (App Blocker, Short-Video Guard, Extra Dim, Keep Screen Awake, Ringer Mode, Pay Safe pause) with explicit checks for missing permissions.

### 5. Auto Wallpaper Engine
- **Shuffle / Folder Mode**: Rotate curated Gallery selections or entire storage folders (`SAF` tree URI) on configurable intervals (`15m`, `30m`, `1h`, `3h`, `6h`, `12h`, `24h`).
- **Day-Wise Mode (Mon–Sun)**: Assign a dedicated wallpaper for each day of the week.
- **Targets**: Apply to Home screen, Lock screen, or Both via `WallpaperHelper` and `WallpaperChangeReceiver`.

### 6. Power Tools, Widgets & System Integrations
- **Power Utilities**: Flashlight (`CameraManager.setTorchMode`), Keep Screen Awake, Extra Dim overlay filter, Multi-Channel Volume Mixer (`media`, `ring`, `alarm`, `notification`), Ringer Profiles (`Normal`, `Vibrate`, `Silent`), Motion Shake Gestures, Charging Target Alert notifications (`80%–100%`), and Battery/RAM/Storage/Display diagnostics.
- **Home-Screen Widget & Quick Settings Tiles**: `ModeMintWidgetProvider` widget plus `LockScreenTileService`, `PowerMenuTileService`, and `VolumeTileService` tiles in Android Quick Settings.
- **Local Backup & Restore**: Export and import ModeMint preferences cleanly as local JSON files.

---

## Navigation & Screens

| Flow / Tab | Screen | Purpose |
| :--- | :--- | :--- |
| **First Launch / Replay** | `OnboardingScreen` | 3-step **Setup Suite** introducing Permissions (with affirmative Accessibility disclosure), Payment & Controls, and Focus/Wallpaper |
| **Bottom Tab 1 — Home** | `HomeScreen` | Greeting & date, clickable Search Tools launcher, Hero System Status + Quick Status cards, Virtual Hardware Keys strip, 2×3 ModeMint Suite grid, customizable Quick Actions, Smart Modes, Usage & Focus summaries |
| **Bottom Tab 2 — Control** | `ControlScreen` | Glowing Floating Pill Configurator (preview, tap/double-tap/swipe gesture rows, opacity slider), Virtual Hardware Keys, Placement & Size controls, Payment Shield radar hub |
| **Bottom Tab 3 — Focus** | `FocusTimerScreen` + `BlockerScreen` | Segmented **Timer**, **Blocking** (Short-Video Guard, Website Blocker, Scheduled App Blocker), and **Wellbeing** (Today's usage & 7-day chart) |
| **Bottom Tab 4 — Tools** | `PowerToolsScreen` + `WallpaperScreen` | Battery & charging info, Audio/Ringer/Volume mixer, Extra Dim, Flashlight, Shake gesture, Wallpaper Manager, Hardware Diagnostics |
| **Top-Right Action** | `PermissionCentreScreen` | Real-time grant checks across 6 Android permissions + prominent AccessibilityService disclosure |
| **Top-Right Action** | `SettingsScreen` | Dark/Light/System theme toggle, Control Pad action toggles, Charging Alert config, Setup Suite replay, Export/Restore JSON, About |

---

## Permissions & On-Device Privacy

ModeMint runs **100% locally** with zero analytics SDKs or remote servers. Each Android permission is requested only when needed and degrades gracefully when denied:

| Permission | Feature Dependency | Handling When Denied |
| :--- | :--- | :--- |
| `BIND_ACCESSIBILITY_SERVICE` | Lock Screen, Power Menu, Screenshot, Payment Shield foreground detection, App Blocker, Website Blocker URL-bar check, Short-Video Guard | Shown via prominent affirmative disclosure (`ConfirmationBottomSheet`) before opening Android Accessibility Settings; floating pill and tools still operate without crashing |
| `SYSTEM_ALERT_WINDOW` | Floating assistant pill & Extra Dim screen filter | Prompts user via Permission Centre / Settings; in-app controls and Quick Settings tiles continue to work |
| `PACKAGE_USAGE_STATS` | Today's app usage breakdown, unlock count, 7-day Wellbeing chart | Displays clear prompt & shortcut to Android Usage Access settings |
| `ACCESS_NOTIFICATION_POLICY` | Ringtone Silent/Vibrate mode switches (Sleep/Work Smart Modes & Power Tools) | Guides user to Do Not Disturb Access settings |
| `POST_NOTIFICATIONS` | Persistent assistant notification & charging alerts (Android 13+) | Requests runtime permission or opens Notification settings |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keeping scheduled blockers, floating pill, and wallpaper rotation alive in background | Opens standard system exemption dialog |
| `SET_WALLPAPER`, `RECEIVE_BOOT_COMPLETED`, `FOREGROUND_SERVICE_SPECIAL_USE`, `WAKE_LOCK`, `VIBRATE` | Wallpaper rotation, boot restore, foreground overlay pill, Keep Awake, haptics | Declared in `AndroidManifest.xml` |

---

## Project Structure

```text
tools_app/
├── assets/images/modemint_logo.png      # ModeMint 'm' gear-key-shield icon artwork
├── docs/
│   ├── ARCHITECTURE.md                  # Architecture, theme tokens, shields & matching logic
│   └── NATIVE_BRIDGE.md                 # Full MethodChannel & Android components reference
├── lib/
│   ├── config/
│   │   └── app_branding.dart            # Centralized Azovyn branding & design-system constants
│   ├── main.dart                        # Entrypoint, ThemeController & first-launch Setup Suite gate
│   ├── models/
│   │   ├── app_settings.dart            # Persistent overlay, placement & gesture settings
│   │   └── smart_mode.dart              # Smart Modes presets, Custom Mode, favorites & recents
│   ├── screens/
│   │   ├── blocker_screen.dart          # Short-Video Guard, Website Blocker, Scheduled App Blocker
│   │   ├── control_screen.dart          # Floating Pill Configurator & Payment Shield
│   │   ├── focus_timer_screen.dart      # Pomodoro Timer, Box Breathing & 7-day Wellbeing
│   │   ├── help_fullscreen_guide.dart   # Fullscreen & gaming overlay docking guide
│   │   ├── home_screen.dart             # 4-tab container, Dashboard & Search launcher
│   │   ├── onboarding_screen.dart       # Setup Suite first-launch onboarding
│   │   ├── permission_centre_screen.dart# Centralized permissions & Accessibility disclosure
│   │   ├── power_tools_screen.dart      # Battery, Volume mixer, Extra Dim, Diagnostics
│   │   ├── settings_screen.dart         # Theme, Control Pad config, Charging alerts, Backup/Restore
│   │   └── wallpaper_screen.dart        # Auto Wallpaper (Gallery, Folder, Day-Wise)
│   ├── services/
│   │   └── native_bridge.dart           # MethodChannel ('com.minimal.buttonassistant/channel')
│   ├── theme/
│   │   └── app_theme.dart               # ModeMintColors (Dark & Light) & Material 3 themes
│   └── widgets/
│       ├── app_picker_sheet.dart        # Searchable installed-apps picker (Social/Payment tabs)
│       └── modemint_components.dart     # Shared UI kit (AppBar, Cards, GradientRingProgress, etc.)
├── android/app/src/main/
│   ├── AndroidManifest.xml
│   ├── kotlin/com/minimal/buttonassistant/button_assistant/
│   │   ├── AppShieldConfig.kt           # SharedPreferences store & URL/schedule/payment matching
│   │   ├── BlockedAppActivity.kt        # Native block shield screen
│   │   ├── BootReceiver.kt              # Re-arms overlay & wallpaper schedule after reboot
│   │   ├── ButtonAccessibilityService.kt# Global actions, Payment Shield, Blocker & URL watcher
│   │   ├── FloatingOverlayService.kt    # Foreground edge/nav-bar capsule & Extra Dim overlay
│   │   ├── LockScreenTileService.kt     # Quick Settings Lock tile
│   │   ├── MainActivity.kt              # Flutter MethodChannel handler & Android system APIs
│   │   ├── ModeMintWidgetProvider.kt    # Home-screen AppWidget provider
│   │   ├── NotificationActionReceiver.kt# Notification control & Pay Safe broadcast actions
│   │   ├── PowerMenuTileService.kt      # Quick Settings Power Menu tile
│   │   ├── QuickNotificationManager.kt  # Persistent control notification & Charging/Pay alerts
│   │   ├── VolumeTileService.kt         # Quick Settings Volume panel tile
│   │   ├── WallpaperChangeReceiver.kt   # Alarm receiver for scheduled wallpaper rotation
│   │   └── WallpaperHelper.kt           # SAF image/folder loading & Home/Lock bitmap fitting
│   └── res/                             # Adaptive launcher icons, widget layouts & XML configs
├── test/
│   └── widget_test.dart                 # Widget & navigation tests with mocked MethodChannel
└── pubspec.yaml                         # Dart SDK ^3.10.7, flutter, shared_preferences ^2.5.5
```

---

## Getting Started & Build Commands

### Prerequisites
- Flutter SDK (`sdk: ^3.10.7`)
- Android SDK with `minSdk = 24` and Java 17 toolchain

### Commands

```bash
# Install packages
flutter pub get

# Static analysis
flutter analyze

# Run Flutter widget tests
flutter test

# Build debug APK
flutter build apk --debug

# Build release APK (configure your own signingConfig in android/app/build.gradle.kts before publishing)
flutter build apk --release
```

---

## Testing & Verification

### Automated Checks
- `flutter analyze` validates all Dart source files with zero lint warnings.
- `flutter test` ([widget_test.dart](test/widget_test.dart)) mocks `MethodChannel('com.minimal.buttonassistant/channel')` to test:
  - First-launch Setup Suite onboarding and skipping/completing into `HomeScreen`.
  - Navigation across **Home**, **Control**, **Focus** (`Timer` / `Blocking` / `Wellbeing`), **Tools**, and **Settings**.
  - `lockScreen` invocation from Quick Actions and Light/Dark theme switching.
  - Website Blocker rule addition and URL normalization (`https://www.reddit.com/r/all/` → `reddit.com/r/all`).
  - `PermissionCentreScreen` denied-state UI and `ConfirmationBottomSheet` Accessibility disclosure.

### Physical Android Device Verification
Because Accessibility events, overlays, and device hardware controls require real OS services, test the following on a physical Android device:
1. Accessibility disclosure acceptance → Android Accessibility Settings → Lock / Screenshot / Power Menu actions.
2. Floating pill overlay (`nav_left`, `nav_center`, `nav_right`, `left_edge`, `right_edge`) and Active Pill Opacity slider.
3. Payment Shield auto-hide inside PhonePe, Paytm, GPay, and banking apps.
4. Short-Video Guard blocking YouTube Shorts / Instagram Reels while keeping normal videos usable.
5. Website Blocker intercepting specific domains in Chrome/Brave/Samsung Internet while keeping other sites open.
6. Usage Access statistics, DND Ringer Mode changes, Flashlight torch toggle, and Auto Wallpaper rotation.

---

## Technical Documentation

- [System Architecture & Visual Design Guide](docs/ARCHITECTURE.md)
- [Native Bridge & Android Services Reference](docs/NATIVE_BRIDGE.md)
