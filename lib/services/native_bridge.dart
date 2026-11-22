import 'package:flutter/services.dart';

/// Bridge to communicate with Android native AccessibilityService,
/// AudioManager, and FloatingOverlayService.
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
}
