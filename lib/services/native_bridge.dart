import 'package:flutter/services.dart';

/// Bridge to communicate with Android native AccessibilityService,
/// FloatingOverlayService, Payment Shield, App Blocker, Shorts Limiter, and Utilities.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('com.minimal.buttonassistant/channel');

  static Future<Map<String, bool>> checkPermissions() async {
    try {
      final Map<dynamic, dynamic>? result = await _channel.invokeMethod('checkPermissions');
      if (result == null) return {};
      return result.map((key, value) => MapEntry(key.toString(), value == true));
    } catch (e) {
      return {
        'accessibility': false,
        'accessibilityRunning': false,
        'overlay': false,
        'notification': false,
        'usageStats': false,
        'batteryOptimization': false,
        'dndAccess': false,
        'serviceRunning': false,
        'notificationEnabled': true,
        'paymentPaused': false,
      };
    }
  }

  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (_) {}
  }

  static Future<void> openOverlaySettings() async {
    try {
      await _channel.invokeMethod('openOverlaySettings');
    } catch (_) {}
  }

  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  static Future<void> openUsageSettings() async {
    try {
      await _channel.invokeMethod('openUsageSettings');
    } catch (_) {}
  }

  static Future<void> openDndSettings() async {
    try {
      await _channel.invokeMethod('openDndSettings');
    } catch (_) {}
  }

  static Future<void> requestBatteryOptimization() async {
    try {
      await _channel.invokeMethod('requestBatteryOptimization');
    } catch (_) {}
  }

  static Future<bool> lockScreen() async {
    try {
      final bool? success = await _channel.invokeMethod('lockScreen');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> showPowerMenu() async {
    try {
      final bool? success = await _channel.invokeMethod('showPowerMenu');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> takeScreenshot() async {
    try {
      final bool? success = await _channel.invokeMethod('takeScreenshot');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> goHome() async {
    try {
      final bool? success = await _channel.invokeMethod('goHome');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> performBack() async {
    try {
      final bool? success = await _channel.invokeMethod('performBack');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openRecents() async {
    try {
      final bool? success = await _channel.invokeMethod('openRecents');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openNotifications() async {
    try {
      final bool? success = await _channel.invokeMethod('openNotifications');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openQuickSettings() async {
    try {
      final bool? success = await _channel.invokeMethod('openQuickSettings');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> restoreSnoozedPill() async {
    try {
      final bool? ok = await _channel.invokeMethod('restoreSnoozedPill');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> volumeUp() async {
    try {
      await _channel.invokeMethod('volumeUp');
    } catch (_) {}
  }

  static Future<void> volumeDown() async {
    try {
      await _channel.invokeMethod('volumeDown');
    } catch (_) {}
  }

  static Future<void> volumeMute() async {
    try {
      await _channel.invokeMethod('volumeMute');
    } catch (_) {}
  }

  static Future<void> openVolumePanel() async {
    try {
      await _channel.invokeMethod('openVolumePanel');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> getVolumeInfo() async {
    try {
      final Map<dynamic, dynamic>? result = await _channel.invokeMethod('getVolumeInfo');
      if (result == null) return {'current': 0, 'max': 15, 'isMuted': false};
      return Map<String, dynamic>.from(result);
    } catch (_) {
      return {'current': 0, 'max': 15, 'isMuted': false};
    }
  }

  static Future<void> setVolume(int volume) async {
    try {
      await _channel.invokeMethod('setVolume', {'volume': volume});
    } catch (_) {}
  }

  static Future<bool> setOverlayServiceEnabled(bool enable) async {
    try {
      final bool? success = await _channel.invokeMethod('setOverlayServiceEnabled', {'enable': enable});
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> getQuickNotificationEnabled() async {
    try {
      final bool? enabled = await _channel.invokeMethod('getQuickNotificationEnabled');
      return enabled ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> setQuickNotificationEnabled(bool enable) async {
    try {
      final bool? ok = await _channel.invokeMethod('setQuickNotificationEnabled', {'enable': enable});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> updateOverlaySettings({
    required bool hideInLandscape,
    required bool autoDockIdle,
    required double dockOpacity,
    required double activeOpacity,
    required String pillSize,
    required String pillPosition,
    required int navBottomMarginDp,
    required double edgeYPercent,
    required bool doubleTapLock,
    required bool swipeVolume,
    required bool hapticFeedback,
    bool? persistentNotification,
  }) async {
    try {
      await _channel.invokeMethod('updateOverlaySettings', {
        'hideInLandscape': hideInLandscape,
        'autoDockIdle': autoDockIdle,
        'dockOpacity': dockOpacity,
        'activeOpacity': activeOpacity,
        'pillSize': pillSize,
        'pillPosition': pillPosition,
        'navBottomMarginDp': navBottomMarginDp,
        'edgeYPercent': edgeYPercent,
        'doubleTapLock': doubleTapLock,
        'swipeVolume': swipeVolume,
        'hapticFeedback': hapticFeedback,
        'persistentNotification': ?persistentNotification,
      });
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> getOverlayNativePosition() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getOverlayNativePosition');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  // --- Payment Shield (PhonePe / Paytm / UPI fix) ---
  static Future<Map<String, dynamic>> getPaymentShieldConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getPaymentShieldConfig');
      if (res == null) {
        return {
          'autoHideOverlay': true,
          'autoPauseAccessibility': false,
          'customPackages': <String>[],
          'isManualPaused': false,
          'pausedRemainingSeconds': 0,
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'autoHideOverlay': true,
        'autoPauseAccessibility': false,
        'customPackages': <String>[],
        'isManualPaused': false,
        'pausedRemainingSeconds': 0,
      };
    }
  }

  static Future<void> savePaymentShieldConfig({
    required bool autoHideOverlay,
    required bool autoPauseAccessibility,
    required List<String> customPackages,
  }) async {
    try {
      await _channel.invokeMethod('savePaymentShieldConfig', {
        'autoHideOverlay': autoHideOverlay,
        'autoPauseAccessibility': autoPauseAccessibility,
        'customPackages': customPackages,
      });
    } catch (_) {}
  }

  static Future<void> pauseForPayment({int minutes = 5}) async {
    try {
      await _channel.invokeMethod('pauseForPayment', {'minutes': minutes});
    } catch (_) {}
  }

  static Future<void> resumeFromPayment() async {
    try {
      await _channel.invokeMethod('resumeFromPayment');
    } catch (_) {}
  }

  static Future<bool> pauseAccessibilityNow() async {
    try {
      final bool? res = await _channel.invokeMethod('pauseAccessibilityNow');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  // --- Strict Focus Lock & Uninstall Protection ---
  static Future<Map<String, dynamic>> getStrictLockConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getStrictLockConfig');
      if (res == null) {
        return {
          'isActive': false,
          'untilMs': 0,
          'remainingSeconds': 0,
          'blockUninstall': true,
          'deviceAdminActive': false,
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'isActive': false,
        'untilMs': 0,
        'remainingSeconds': 0,
        'blockUninstall': true,
        'deviceAdminActive': false,
      };
    }
  }

  static Future<Map<String, dynamic>> activateStrictLock({
    required int durationMinutes,
    bool blockUninstall = true,
  }) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('activateStrictLock', {
        'durationMinutes': durationMinutes,
        'blockUninstall': blockUninstall,
      });
      if (res == null) return getStrictLockConfig();
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return getStrictLockConfig();
    }
  }

  static Future<bool> isDeviceAdminActive() async {
    try {
      final bool? res = await _channel.invokeMethod('isDeviceAdminActive');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  // --- Background Focus / Break Chronometer ---
  static Future<int> scheduleFocusTimer({
    required int totalSeconds,
    required int remainingSeconds,
    required bool isBreak,
    required String tag,
    int restoreRingerMode = -1,
  }) async {
    try {
      final int? endMs = await _channel.invokeMethod('scheduleFocusTimer', {
        'totalSeconds': totalSeconds,
        'remainingSeconds': remainingSeconds,
        'isBreak': isBreak,
        'tag': tag,
        'restoreRingerMode': restoreRingerMode,
      });
      return endMs ?? (DateTime.now().millisecondsSinceEpoch + remainingSeconds * 1000);
    } catch (_) {
      return DateTime.now().millisecondsSinceEpoch + remainingSeconds * 1000;
    }
  }

  static Future<void> pauseFocusTimer(int remainingSeconds) async {
    try {
      await _channel.invokeMethod('pauseFocusTimer', {
        'remainingSeconds': remainingSeconds,
      });
    } catch (_) {}
  }

  static Future<void> resetFocusTimer({
    required int totalSeconds,
    required bool isBreak,
    required String tag,
  }) async {
    try {
      await _channel.invokeMethod('resetFocusTimer', {
        'totalSeconds': totalSeconds,
        'isBreak': isBreak,
        'tag': tag,
      });
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> getFocusTimerState() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getFocusTimerState');
      if (res == null) {
        return {
          'isRunning': false,
          'endMs': 0,
          'totalSeconds': 25 * 60,
          'remainingSeconds': 0,
          'pausedRemainingSeconds': 0,
          'isBreak': false,
          'tag': 'Deep Work',
          'completedPending': false,
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'isRunning': false,
        'endMs': 0,
        'totalSeconds': 25 * 60,
        'remainingSeconds': 0,
        'pausedRemainingSeconds': 0,
        'isBreak': false,
        'tag': 'Deep Work',
        'completedPending': false,
      };
    }
  }

  static Future<void> ackFocusTimerCompleted() async {
    try {
      await _channel.invokeMethod('ackFocusTimerCompleted');
    } catch (_) {}
  }

  static Future<int> consumePendingTab() async {
    try {
      final int? tab = await _channel.invokeMethod('consumePendingTab');
      return tab ?? -1;
    } catch (_) {
      return -1;
    }
  }

  static void setTabOpenListener(void Function(int tabIndex) onOpenTab) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openTab' && call.arguments is int) {
        onOpenTab(call.arguments as int);
      }
    });
  }

  static Future<bool> requestDeviceAdmin() async {
    try {
      final bool? res = await _channel.invokeMethod('requestDeviceAdmin');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> removeDeviceAdmin() async {
    try {
      final bool? res = await _channel.invokeMethod('removeDeviceAdmin');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  // --- Installed Apps Picker ---
  static Future<List<Map<String, dynamic>>> getInstalledApps({bool includeIcons = false}) async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod('getInstalledApps', {
        'includeIcons': includeIcons,
      });
      if (list == null) return [];
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, String>> getAppIcons(List<String> packages) async {
    if (packages.isEmpty) return {};
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getAppIcons', {
        'packages': packages,
      });
      if (res == null) return {};
      return res.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
    } catch (_) {
      return {};
    }
  }

  // --- Scheduled App Blocker ---
  static Future<Map<String, dynamic>> getAppBlockerConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getAppBlockerConfig');
      if (res == null) {
        return {
          'enabled': false,
          'strictNow': false,
          'blockedPackages': <String>[],
          'schedules': <Map<String, dynamic>>[],
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'enabled': false,
        'strictNow': false,
        'blockedPackages': <String>[],
        'schedules': <Map<String, dynamic>>[],
      };
    }
  }

  static Future<void> saveAppBlockerConfig({
    required bool enabled,
    required bool strictNow,
    required List<String> blockedPackages,
    required List<Map<String, dynamic>> schedules,
  }) async {
    try {
      await _channel.invokeMethod('saveAppBlockerConfig', {
        'enabled': enabled,
        'strictNow': strictNow,
        'blockedPackages': blockedPackages,
        'schedules': schedules,
      });
    } catch (_) {}
  }

  // --- Specific Website Blocker ---
  static Future<Map<String, dynamic>> getWebsiteBlockerConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getWebsiteBlockerConfig');
      if (res == null) {
        return {
          'enabled': false,
          'followSchedule': false,
          'blockedWebsites': <String>[],
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'enabled': false,
        'followSchedule': false,
        'blockedWebsites': <String>[],
      };
    }
  }

  static Future<List<String>> saveWebsiteBlockerConfig({
    required bool enabled,
    required bool followSchedule,
    required List<String> blockedWebsites,
  }) async {
    try {
      final List<dynamic>? res = await _channel.invokeMethod('saveWebsiteBlockerConfig', {
        'enabled': enabled,
        'followSchedule': followSchedule,
        'blockedWebsites': blockedWebsites,
      });
      if (res != null) {
        return res.map((e) => e.toString()).toList();
      }
      return blockedWebsites;
    } catch (_) {
      return blockedWebsites;
    }
  }

  // --- All-App Short-Video Blocker & Daily Scroll Limit ---
  static Future<Map<String, dynamic>> getShortsConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getShortsConfig');
      if (res == null) {
        return {
          'mode': 'off',
          'dailyLimit': 10,
          'countToday': 0,
          'youtubeShorts': true,
          'instagramReels': true,
          'facebookReels': true,
          'snapchatSpotlight': false,
          'dedicatedShortApps': true,
          'customShortApps': <String>[],
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'mode': 'off',
        'dailyLimit': 10,
        'countToday': 0,
        'youtubeShorts': true,
        'instagramReels': true,
        'facebookReels': true,
        'snapchatSpotlight': false,
        'dedicatedShortApps': true,
        'customShortApps': <String>[],
      };
    }
  }

  static Future<void> saveShortsConfig({
    required String mode,
    required int dailyLimit,
    required bool youtubeShorts,
    required bool instagramReels,
    required bool facebookReels,
    required bool snapchatSpotlight,
    required bool dedicatedShortApps,
    required List<String> customShortApps,
  }) async {
    try {
      await _channel.invokeMethod('saveShortsConfig', {
        'mode': mode,
        'dailyLimit': dailyLimit,
        'youtubeShorts': youtubeShorts,
        'instagramReels': instagramReels,
        'facebookReels': facebookReels,
        'snapchatSpotlight': snapchatSpotlight,
        'dedicatedShortApps': dedicatedShortApps,
        'customShortApps': customShortApps,
      });
    } catch (_) {}
  }

  static Future<void> resetShortsToday() async {
    try {
      await _channel.invokeMethod('resetShortsToday');
    } catch (_) {}
  }

  // --- Auto Wallpaper (Gallery / Folder / Day-Wise) ---
  static Future<Map<String, dynamic>> getWallpaperConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getWallpaperConfig');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveWallpaperConfig({
    required bool enabled,
    required String mode,
    required String source,
    required String target,
    required int intervalMinutes,
    required bool shuffleRandom,
  }) async {
    try {
      await _channel.invokeMethod('saveWallpaperConfig', {
        'enabled': enabled,
        'mode': mode,
        'source': source,
        'target': target,
        'intervalMinutes': intervalMinutes,
        'shuffleRandom': shuffleRandom,
      });
    } catch (_) {}
  }

  static Future<List<String>?> pickWallpaperImages() async {
    try {
      final List<dynamic>? res = await _channel.invokeMethod('pickWallpaperImages');
      if (res == null) return null;
      return res.map((e) => e.toString()).toList();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> pickWallpaperFolder() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('pickWallpaperFolder');
      if (res == null) return null;
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, String>?> pickDayWallpaper(String day) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('pickDayWallpaper', {'day': day});
      if (res == null) return null;
      return res.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return null;
    }
  }

  static Future<List<String>> removeWallpaperImage(String uri) async {
    try {
      final List<dynamic>? res = await _channel.invokeMethod('removeWallpaperImage', {'uri': uri});
      if (res == null) return [];
      return res.map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, String>> clearDayWallpaper(String day) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('clearDayWallpaper', {'day': day});
      if (res == null) return {};
      return res.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<bool> applyWallpaperNow() async {
    try {
      final bool? ok = await _channel.invokeMethod('applyWallpaperNow');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, String>> getWallpaperThumbnails(List<String> uris) async {
    if (uris.isEmpty) return {};
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getWallpaperThumbnails', {'uris': uris});
      if (res == null) return {};
      return res.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
    } catch (_) {
      return {};
    }
  }

  // --- Digital Wellbeing & Screen Time ---
  static Future<List<Map<String, dynamic>>> getTodayUsageStats() async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod('getTodayUsageStats');
      if (list == null) return [];
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<int> getDeviceUnlockCount() async {
    try {
      final int? count = await _channel.invokeMethod('getDeviceUnlockCount');
      return count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  // --- Utilities ---
  static Future<bool> toggleTorch([bool? enable]) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('toggleTorch', {'enable': enable});
      return (res?['isOn'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setKeepScreenOn(bool keepOn) async {
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'keepOn': keepOn});
    } catch (_) {}
  }

  static Future<int> getRingerMode() async {
    try {
      final int? mode = await _channel.invokeMethod('getRingerMode');
      return mode ?? 2;
    } catch (_) {
      return 2;
    }
  }

  static Future<bool> setRingerMode(int mode) async {
    try {
      final bool? ok = await _channel.invokeMethod('setRingerMode', {'mode': mode});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> getBatteryInfo() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getBatteryInfo');
      if (res == null) return {'level': 100, 'isCharging': false, 'temperature': 25.0};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'level': 100, 'isCharging': false, 'temperature': 25.0};
    }
  }

  static Future<Map<String, dynamic>> getSystemDiagnostics() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getSystemDiagnostics');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> getMultiStreamVolumes() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getMultiStreamVolumes');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  static Future<bool> setSpecificStreamVolume(String stream, int volume) async {
    try {
      await _channel.invokeMethod('setSpecificStreamVolume', {'stream': stream, 'volume': volume});
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setExtraDim({
    required bool enable,
    double opacity = 0.35,
    double? warmth,
  }) async {
    try {
      await _channel.invokeMethod('setExtraDim', {
        'enable': enable,
        'opacity': opacity,
        'warmth': ?warmth,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> getExtraDimSettings() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getExtraDimSettings');
      if (res == null) return {'enabled': false, 'opacity': 0.35, 'warmth': 0.0};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'enabled': false, 'opacity': 0.35, 'warmth': 0.0};
    }
  }

  // --- Per-App Daily Time Limits ---
  static Future<Map<String, int>> getAppDailyLimits() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getAppDailyLimits');
      if (res == null) return {};
      return res.map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, int>> saveAppDailyLimits(Map<String, int> limits) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('saveAppDailyLimits', {
        'limits': limits,
      });
      if (res == null) return limits;
      return res.map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
    } catch (_) {
      return limits;
    }
  }

  static Future<int> getTodayPackageUsageMinutes(String packageName) async {
    try {
      final int? mins = await _channel.invokeMethod('getTodayPackageUsageMinutes', {
        'packageName': packageName,
      });
      return mins ?? 0;
    } catch (_) {
      return 0;
    }
  }

  // --- Battery Safety Alerts (Low / Overheat) ---
  static Future<Map<String, bool>> getBatteryAlertsConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getBatteryAlertsConfig');
      if (res == null) return {'lowBatteryEnabled': false, 'overheatEnabled': false};
      return res.map((k, v) => MapEntry(k.toString(), v == true));
    } catch (_) {
      return {'lowBatteryEnabled': false, 'overheatEnabled': false};
    }
  }

  static Future<void> saveBatteryAlertsConfig({
    required bool lowBatteryEnabled,
    required bool overheatEnabled,
  }) async {
    try {
      await _channel.invokeMethod('saveBatteryAlertsConfig', {
        'lowBatteryEnabled': lowBatteryEnabled,
        'overheatEnabled': overheatEnabled,
      });
    } catch (_) {}
  }

  static Future<bool> setShakeAction(String action) async {
    try {
      await _channel.invokeMethod('setShakeAction', {'action': action});
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getShakeAction() async {
    try {
      final String? res = await _channel.invokeMethod('getShakeAction');
      return res ?? 'none';
    } catch (_) {
      return 'none';
    }
  }

  static Future<List<Map<String, dynamic>>> getWeeklyUsageStats() async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod('getWeeklyUsageStats');
      if (list == null) return [];
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, bool>> getControlPadConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getControlPadConfig');
      if (res == null) {
        return {
          'showLock': true,
          'showPower': true,
          'showVolume': true,
          'showScreenshot': true,
          'showPaySafe': true,
          'showHide': true,
        };
      }
      return res.map((k, v) => MapEntry(k.toString(), v == true));
    } catch (_) {
      return {
        'showLock': true,
        'showPower': true,
        'showVolume': true,
        'showScreenshot': true,
        'showPaySafe': true,
        'showHide': true,
      };
    }
  }

  static Future<void> saveControlPadConfig(Map<String, bool> config) async {
    try {
      await _channel.invokeMethod('saveControlPadConfig', config);
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> getChargingAlertConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getChargingAlertConfig');
      if (res == null) return {'enabled': false, 'targetLevel': 90};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'enabled': false, 'targetLevel': 90};
    }
  }

  static Future<void> saveChargingAlertConfig({required bool enabled, required int targetLevel}) async {
    try {
      await _channel.invokeMethod('saveChargingAlertConfig', {
        'enabled': enabled,
        'targetLevel': targetLevel,
      });
    } catch (_) {}
  }

  static Future<bool> exportBackupJson(String json) async {
    try {
      final bool? ok = await _channel.invokeMethod('exportBackupJson', {'json': json});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> importBackupJson() async {
    try {
      final String? res = await _channel.invokeMethod('importBackupJson');
      return res;
    } catch (_) {
      return null;
    }
  }

  // --- Context-Aware Floating Console Profiles ---
  static Future<Map<String, dynamic>> getAppProfilesConfig() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getAppProfilesConfig');
      if (res == null) {
        return {
          'enabled': true,
          'profiles': <dynamic>[],
          'activeForegroundPkg': '',
          'activeProfileSource': 'default',
        };
      }
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {
        'enabled': true,
        'profiles': <dynamic>[],
        'activeForegroundPkg': '',
        'activeProfileSource': 'default',
      };
    }
  }

  static Future<bool> setContextProfilesEnabled(bool enabled) async {
    try {
      final bool? ok = await _channel.invokeMethod('setContextProfilesEnabled', {'enabled': enabled});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> saveAppProfile(Map<String, dynamic> profile) async {
    try {
      final bool? ok = await _channel.invokeMethod('saveAppProfile', profile);
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteAppProfile(String packageName) async {
    try {
      final bool? ok = await _channel.invokeMethod('deleteAppProfile', {'packageName': packageName});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> getKeepScreenOnState() async {
    try {
      final bool? res = await _channel.invokeMethod('getKeepScreenOnState');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isTorchOn() async {
    try {
      final bool? res = await _channel.invokeMethod('isTorchOn');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  // --- Device Reliability & Self-Check Centre ---
  static Future<Map<String, dynamic>> getReliabilitySnapshot({String? activeSmartMode}) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getReliabilitySnapshot', {
        'activeSmartMode': ?activeSmartMode,
      });
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> runDiagnosticProbe(String componentId) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('runDiagnosticProbe', {
        'componentId': componentId,
      });
      if (res == null) return {'ok': false, 'detail': 'Diagnostics unavailable.'};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'ok': false, 'detail': 'Failed to run diagnostic check.'};
    }
  }

  static Future<bool> openReliabilitySettings(String target) async {
    try {
      final bool? ok = await _channel.invokeMethod('openReliabilitySettings', {'target': target});
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> generateDiagnosticReport({
    required String appVersion,
    String? activeSmartMode,
  }) async {
    try {
      final String? res = await _channel.invokeMethod('generateDiagnosticReport', {
        'appVersion': appVersion,
        'activeSmartMode': ?activeSmartMode,
      });
      return res ?? '{}';
    } catch (_) {
      return '{}';
    }
  }

  static Future<bool> clearDiagnosticLogs() async {
    try {
      final bool? ok = await _channel.invokeMethod('clearDiagnosticLogs');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
