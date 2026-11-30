# ModeMint NativeBridge & Android Components Reference

Flutter communicates with Kotlin Android APIs exclusively through:

- **MethodChannel**: `com.minimal.buttonassistant/channel`
- **Dart Wrapper**: [lib/services/native_bridge.dart](file:///c:/Users/sulat/Desktop/projects/flutter_workspace/tools_app/lib/services/native_bridge.dart)
- **Android Host**: [MainActivity.kt](file:///c:/Users/sulat/Desktop/projects/flutter_workspace/tools_app/android/app/src/main/kotlin/com/minimal/buttonassistant/button_assistant/MainActivity.kt)

---

## 1. MethodChannel Reference

### Permissions & System Settings
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `checkPermissions` | — | Map of booleans: `accessibility`, `accessibilityRunning`, `overlay`, `notification`, `usageStats`, `batteryOptimization`, `dndAccess`, `serviceRunning`, `paymentPaused` |
| `openAccessibilitySettings` | — | Opens `Settings.ACTION_ACCESSIBILITY_SETTINGS` |
| `openOverlaySettings` | — | Opens `Settings.ACTION_MANAGE_OVERLAY_PERMISSION` for ModeMint |
| `openNotificationSettings` | — | Requests `POST_NOTIFICATIONS` on Android 13+ or opens app notification settings |
| `openUsageSettings` | — | Opens `Settings.ACTION_USAGE_ACCESS_SETTINGS` |
| `openDndSettings` | — | Opens `Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS` |
| `requestBatteryOptimization` | — | Opens battery optimization exemption request |

### Virtual Hardware Actions & Volume
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `lockScreen` | — | Calls `ButtonAccessibilityService.lockScreen()` (`bool`) |
| `showPowerMenu` | — | Calls `ButtonAccessibilityService.showPowerMenu()` (`bool`) |
| `takeScreenshot` | — | Calls `ButtonAccessibilityService.takeScreenshot()` (`bool`) |
| `volumeUp` / `volumeDown` / `volumeMute` | — | Adjusts media volume or invokes Accessibility volume actions (`API 34+`) |
| `openVolumePanel` | — | Opens Android system volume UI |
| `getVolumeInfo` | — | `{current, max, isMuted}` |
| `setVolume` | `{volume: int}` | Sets `STREAM_MUSIC` index |
| `getMultiStreamVolumes` | — | `{media, ring, alarm, notification}` current/max/muted maps |
| `setSpecificStreamVolume` | `{stream: String, volume: int}` | Updates stream volume cleanly |

### Floating Overlay & Control Pad
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `setOverlayServiceEnabled` | `{enabled: bool}` | Starts or stops `FloatingOverlayService` |
| `updateOverlaySettings` | `{hideInLandscape, autoDockIdle, dockOpacity, activeOpacity, pillSize, pillPosition, navBottomMarginDp, edgeYPercent, doubleTapLock, swipeVolume, hapticFeedback}` | Syncs overlay layout/behavior live |
| `getOverlayNativePosition` | — | `{pillPosition, navBottomMarginDp, edgeYPercent}` |
| `getControlPadConfig` | — | `{showLock, showPower, showVolume, showScreenshot, showPaySafe, showHide}` |
| `saveControlPadConfig` | `Map<String, bool>` | Saves Quick Pad tile visibility |

### Payment Shield
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `getPaymentShieldConfig` | — | `{autoHideOverlay, autoPauseAccessibility, customPackages, isManualPaused, pausedRemainingSeconds}` |
| `savePaymentShieldConfig` | `{autoHideOverlay, autoPauseAccessibility, customPackages}` | Saves payment-shield behavior & custom app list |
| `pauseForPayment` | `{minutes: int}` | Temporarily pauses overlay/shields & posts resume notification |
| `resumeFromPayment` | — | Resumes immediately and clears pause timer |
| `pauseAccessibilityNow` | — | Calls `disableSelf()` on API 24+ and posts 1-tap restore prompt |

### Installed Apps, App Blocker, Website Blocker & Short-Video Guard
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `getInstalledApps` | `{includeIcons: bool}` | Launchable apps with `packageName`, `appName`, `isSocial`, `isPayment`, optional `icon` base64 |
| `getAppIcons` | `{packages: List<String>}` | Lazy-loaded base64 icons (`max 30` per batch) |
| `getAppBlockerConfig` | — | `{enabled, strictNow, blockedPackages, schedules}` |
| `saveAppBlockerConfig` | `{enabled, strictNow, blockedPackages, schedules}` | Persists restricted apps & weekday schedule windows |
| `getWebsiteBlockerConfig` | — | `{enabled, followSchedule, blockedWebsites}` |
| `saveWebsiteBlockerConfig` | `{enabled, followSchedule, blockedWebsites}` | Normalizes rules (`AppShieldConfig.normalizeWebsiteRule`) & returns sorted saved rules |
| `getShortsConfig` | — | `{mode, dailyLimit, countToday, youtubeShorts, instagramReels, facebookReels, snapchatSpotlight, dedicatedShortApps, customShortApps}` |
| `saveShortsConfig` | `{mode, dailyLimit, youtubeShorts, instagramReels, facebookReels, snapchatSpotlight, dedicatedShortApps, customShortApps}` | Persists short-video guard settings |
| `resetShortsToday` | — | Resets `yt_shorts_count_today` to `0` |

### Auto Wallpaper Engine
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `getWallpaperConfig` | — | `{enabled, mode, source, target, intervalMinutes, shuffleRandom, galleryUris, folderUri, folderName, folderImageCount, dayUris}` |
| `saveWallpaperConfig` | `{enabled, mode, source, target, intervalMinutes, shuffleRandom}` | Saves config and schedules/cancels `AlarmManager` via `WallpaperChangeReceiver` |
| `pickWallpaperImages` | — | Opens multi-image SAF picker with persisted URI permissions |
| `pickWallpaperFolder` | — | Opens `ACTION_OPEN_DOCUMENT_TREE` SAF folder picker |
| `pickDayWallpaper` | `{day: String}` | Assigns wallpaper URI for ISO weekday `"1".."7"` |
| `removeWallpaperImage` | `{uri: String}` | Removes one URI from Gallery pool |
| `clearDayWallpaper` | `{day: String}` | Clears day-specific wallpaper |
| `applyWallpaperNow` | — | Immediately applies current shuffle/day-wise wallpaper |
| `getWallpaperThumbnails` | `{uris: List<String>}` | Returns downsampled base64 thumbnails |

### Digital Wellbeing, Utilities, Charging Alerts & Backup
| Method | Arguments | Return / Behavior |
| :--- | :--- | :--- |
| `getTodayUsageStats` | — | App foreground minutes for today (requires `UsageStats`) |
| `getWeeklyUsageStats` | — | 7-day daily screen-time minutes list (`{dayShort, minutes, isToday}`) |
| `getDeviceUnlockCount` | — | Unlocks recorded today via `UsageEvents` |
| `toggleTorch` | `{enable: bool?}` | Toggles rear camera flashlight via `CameraManager.setTorchMode`; returns `{success, isOn}` |
| `setKeepScreenOn` | `{keepOn: bool}` | Toggles `FLAG_KEEP_SCREEN_ON` on `MainActivity` window |
| `getRingerMode` / `setRingerMode` | `{mode: int}` | `0` Silent, `1` Vibrate, `2` Normal (requires DND policy access for Silent/Vibrate changes on modern Android) |
| `getBatteryInfo` | — | `{level, isCharging, temperature, voltageMv, pluggedType, health}` |
| `getSystemDiagnostics` | — | `{ramTotalMb, ramAvailMb, ramUsedMb, ramPercent, storageTotalGb, storageFreeGb, storageUsedGb, storagePercent, refreshRate, screenWidth, screenHeight, densityDpi, model, brand, androidVersion, sdkInt, uptime}` |
| `setExtraDim` / `getExtraDimSettings` | `{enable: bool, opacity: double}` | Manages dim window filter inside `FloatingOverlayService` |
| `setShakeAction` / `getShakeAction` | `{action: String}` | Reads/writes double-shake trigger action (`none`, `torch`, `lock`) |
| `getChargingAlertConfig` / `saveChargingAlertConfig` | `{enabled: bool, targetLevel: int}` | Configures battery threshold notification |
| `exportBackupJson` / `importBackupJson` | `{json: String}` / — | Uses Storage Access Framework (`CREATE_DOCUMENT` / `OPEN_DOCUMENT`) for local JSON backup/restore |

---

## 2. Registered Android Manifest Components

- **Activities**:
  - `.MainActivity` (`LAUNCHER`)
  - `.BlockedAppActivity` (`excludeFromRecents="true"`, `noHistory="true"`)
- **Services**:
  - `.ButtonAccessibilityService` (`BIND_ACCESSIBILITY_SERVICE`)
  - `.FloatingOverlayService` (`foregroundServiceType="specialUse"`)
  - `.LockScreenTileService` (`BIND_QUICK_SETTINGS_TILE`)
  - `.PowerMenuTileService` (`BIND_QUICK_SETTINGS_TILE`)
  - `.VolumeTileService` (`BIND_QUICK_SETTINGS_TILE`)
- **Receivers**:
  - `.NotificationActionReceiver` (`ACTION_VOL_UP`, `ACTION_VOL_DOWN`, `ACTION_VOL_MUTE`, `ACTION_LOCK`, `ACTION_POWER_MENU`, `ACTION_TOGGLE_OVERLAY`, `ACTION_PAUSE_FOR_PAYMENT`, `ACTION_RESUME_FROM_PAYMENT`)
  - `.BootReceiver` (`BOOT_COMPLETED`)
  - `.WallpaperChangeReceiver`
  - `.ModeMintWidgetProvider` (`APPWIDGET_UPDATE`, configured via `@xml/modemint_widget_info`)
