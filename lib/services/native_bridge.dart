import 'package:flutter/services.dart';

/// Bridge to communicate with Android native AccessibilityService,
/// AudioManager, UsageStatsManager, CameraManager, and FloatingOverlayService.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('com.minimal.buttonassistant/channel');

  /// Check status of all required and recommended permissions
  static Future<Map<String, bool>> checkPermissions() async {
    try {
      final Map<dynamic, dynamic>? result = await _channel.invokeMethod('checkPermissions');
      if (result == null) return {};
      return result.map((key, value) => MapEntry(key.toString(), value as bool));
    } catch (e) {
      return {
        'accessibility': false,
        'overlay': false,
        'notification': false,
        'usageStats': false,
        'batteryOptimization': false,
        'serviceRunning': false,
      };
    }
  }

  /// Open Android Accessibility Settings so the user can enable ButtonAssistant
  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (_) {}
  }

  /// Open Overlay (Display over other apps) settings
  static Future<void> openOverlaySettings() async {
    try {
      await _channel.invokeMethod('openOverlaySettings');
    } catch (_) {}
  }

  /// Open App Notification settings
  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  /// Open Android Usage Access settings for screen time & focus tracking
  static Future<void> openUsageSettings() async {
    try {
      await _channel.invokeMethod('openUsageSettings');
    } catch (_) {}
  }

  /// Request Battery Optimization exemption
  static Future<void> requestBatteryOptimization() async {
    try {
      await _channel.invokeMethod('requestBatteryOptimization');
    } catch (_) {}
  }

  /// Perform Screen Lock cleanly via AccessibilityService
  static Future<bool> lockScreen() async {
    try {
      final bool? success = await _channel.invokeMethod('lockScreen');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Open system Power / Restart / Emergency menu
  static Future<bool> showPowerMenu() async {
    try {
      final bool? success = await _channel.invokeMethod('showPowerMenu');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Take screenshot (replaces Power + Vol Down)
  static Future<bool> takeScreenshot() async {
    try {
      final bool? success = await _channel.invokeMethod('takeScreenshot');
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Increase system volume
  static Future<void> volumeUp() async {
    try {
      await _channel.invokeMethod('volumeUp');
    } catch (_) {}
  }

  /// Decrease system volume
  static Future<void> volumeDown() async {
    try {
      await _channel.invokeMethod('volumeDown');
    } catch (_) {}
  }

  /// Toggle mute
  static Future<void> volumeMute() async {
    try {
      await _channel.invokeMethod('volumeMute');
    } catch (_) {}
  }

  /// Open native volume panel
  static Future<void> openVolumePanel() async {
    try {
      await _channel.invokeMethod('openVolumePanel');
    } catch (_) {}
  }

  /// Query current volume and max volume
  static Future<Map<String, dynamic>> getVolumeInfo() async {
    try {
      final Map<dynamic, dynamic>? result = await _channel.invokeMethod('getVolumeInfo');
      if (result == null) return {'current': 0, 'max': 15, 'isMuted': false};
      return Map<String, dynamic>.from(result);
    } catch (_) {
      return {'current': 0, 'max': 15, 'isMuted': false};
    }
  }

  /// Set volume directly
  static Future<void> setVolume(int volume) async {
    try {
      await _channel.invokeMethod('setVolume', {'volume': volume});
    } catch (_) {}
  }

  /// Start or stop the floating overlay service
  static Future<bool> setOverlayServiceEnabled(bool enable) async {
    try {
      final bool? success = await _channel.invokeMethod('setOverlayServiceEnabled', {'enable': enable});
      return success ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Update overlay appearance, fullscreen safeguards, and gesture preferences
  static Future<void> updateOverlaySettings({
    required bool hideInLandscape,
    required bool autoDockIdle,
    required double dockOpacity,
    required double activeOpacity,
    required String pillSize,
    required bool doubleTapLock,
    required bool swipeVolume,
    required bool hapticFeedback,
  }) async {
    try {
      await _channel.invokeMethod('updateOverlaySettings', {
        'hideInLandscape': hideInLandscape,
        'autoDockIdle': autoDockIdle,
        'dockOpacity': dockOpacity,
        'activeOpacity': activeOpacity,
        'pillSize': pillSize,
        'doubleTapLock': doubleTapLock,
        'swipeVolume': swipeVolume,
        'hapticFeedback': hapticFeedback,
      });
    } catch (_) {}
  }

  // --- Regain Digital Wellbeing & Screen Time ---
  /// Retrieve top apps used today with foreground minutes
  static Future<List<Map<String, dynamic>>> getTodayUsageStats() async {
    try {
      final List<dynamic>? list = await _channel.invokeMethod('getTodayUsageStats');
      if (list == null) return [];
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Retrieve today's device unlock count
  static Future<int> getDeviceUnlockCount() async {
    try {
      final int? count = await _channel.invokeMethod('getDeviceUnlockCount');
      return count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  // --- Modern Essential Utilities ---
  /// Toggle Flashlight / Torch
  static Future<bool> toggleTorch([bool? enable]) async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('toggleTorch', {'enable': enable});
      return (res?['isOn'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Keep Screen Awake / Always On (Caffeine Mode for Studying & Reading)
  static Future<void> setKeepScreenOn(bool keepOn) async {
    try {
      await _channel.invokeMethod('setKeepScreenOn', {'keepOn': keepOn});
    } catch (_) {}
  }

  /// Get current Ringer Mode (0=Silent, 1=Vibrate, 2=Normal)
  static Future<int> getRingerMode() async {
    try {
      final int? mode = await _channel.invokeMethod('getRingerMode');
      return mode ?? 2;
    } catch (_) {
      return 2;
    }
  }

  /// Set Ringer Mode (0=Silent, 1=Vibrate, 2=Normal)
  static Future<void> setRingerMode(int mode) async {
    try {
      await _channel.invokeMethod('setRingerMode', {'mode': mode});
    } catch (_) {}
  }

  /// Retrieve Battery Info (level, isCharging, temperature)
  static Future<Map<String, dynamic>> getBatteryInfo() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getBatteryInfo');
      if (res == null) return {'level': 100, 'isCharging': false, 'temperature': 25.0};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'level': 100, 'isCharging': false, 'temperature': 25.0};
    }
  }

  /// Get comprehensive hardware & system diagnostics (RAM, Storage, Refresh Rate, Specs, Uptime)
  static Future<Map<String, dynamic>> getSystemDiagnostics() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getSystemDiagnostics');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  /// Get independent volume levels for Media, Ring, Alarm, and Notification
  static Future<Map<String, dynamic>> getMultiStreamVolumes() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getMultiStreamVolumes');
      if (res == null) return {};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {};
    }
  }

  /// Set volume for a specific stream ('media', 'ring', 'alarm', 'notification')
  static Future<bool> setSpecificStreamVolume(String stream, int volume) async {
    try {
      await _channel.invokeMethod('setSpecificStreamVolume', {'stream': stream, 'volume': volume});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Toggle or update Extra Dim (Night Eye Comfort Filter) overlay
  static Future<bool> setExtraDim({required bool enable, double opacity = 0.35}) async {
    try {
      await _channel.invokeMethod('setExtraDim', {'enable': enable, 'opacity': opacity});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Get Extra Dim settings
  static Future<Map<String, dynamic>> getExtraDimSettings() async {
    try {
      final Map<dynamic, dynamic>? res = await _channel.invokeMethod('getExtraDimSettings');
      if (res == null) return {'enabled': false, 'opacity': 0.35};
      return Map<String, dynamic>.from(res);
    } catch (_) {
      return {'enabled': false, 'opacity': 0.35};
    }
  }

  /// Set Shake Gesture action ('none', 'torch', 'lock')
  static Future<bool> setShakeAction(String action) async {
    try {
      await _channel.invokeMethod('setShakeAction', {'action': action});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Get current Shake Gesture action
  static Future<String> getShakeAction() async {
    try {
      final String? res = await _channel.invokeMethod('getShakeAction');
      return res ?? 'none';
    } catch (_) {
      return 'none';
    }
  }
}
