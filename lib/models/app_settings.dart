import 'package:shared_preferences/shared_preferences.dart';
import '../services/native_bridge.dart';

/// Manages and persists user settings for Button Assistant
class AppSettings {
  static const String _keyOverlayEnabled = 'service_enabled';
  static const String _keyHideInLandscape = 'hide_in_landscape';
  static const String _keyAutoDockIdle = 'auto_dock_idle';
  static const String _keyDockOpacity = 'dock_opacity';
  static const String _keyActiveOpacity = 'active_opacity';
  static const String _keyPillSize = 'pill_size';
  static const String _keyPillPosition = 'pill_position';
  static const String _keyNavBottomMarginDp = 'nav_bottom_margin_dp';
  static const String _keyEdgeYPercent = 'edge_y_percent';
  static const String _keyDoubleTapLock = 'double_tap_lock';
  static const String _keySwipeVolume = 'swipe_volume';
  static const String _keyHapticFeedback = 'haptic_feedback';
  static const String _keyPersistentNotification = 'notification_enabled';

  bool overlayEnabled = false;
  bool hideInLandscape = true;
  bool autoDockIdle = true;
  double dockOpacity = 0.28;
  double activeOpacity = 0.88;
  String pillSize = 'medium'; // 'small', 'medium', 'large'
  String pillPosition = 'right_edge'; // 'left_edge', 'right_edge', 'nav_left', 'nav_center', 'nav_right'
  int navBottomMarginDp = 10;
  double edgeYPercent = 0.36;
  bool doubleTapLock = true;
  bool swipeVolume = true;
  bool hapticFeedback = true;
  bool persistentNotification = true;

  bool get isNavBarMode =>
      pillPosition == 'nav_left' ||
      pillPosition == 'nav_center' ||
      pillPosition == 'nav_right';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    overlayEnabled = prefs.getBool(_keyOverlayEnabled) ?? false;
    hideInLandscape = prefs.getBool(_keyHideInLandscape) ?? true;
    autoDockIdle = prefs.getBool(_keyAutoDockIdle) ?? true;
    dockOpacity = prefs.getDouble(_keyDockOpacity) ?? 0.28;
    activeOpacity = prefs.getDouble(_keyActiveOpacity) ?? 0.88;
    pillSize = prefs.getString(_keyPillSize) ?? 'medium';
    pillPosition = prefs.getString(_keyPillPosition) ?? 'right_edge';
    navBottomMarginDp = prefs.getInt(_keyNavBottomMarginDp) ?? 10;
    edgeYPercent = prefs.getDouble(_keyEdgeYPercent) ?? 0.36;
    doubleTapLock = prefs.getBool(_keyDoubleTapLock) ?? true;
    swipeVolume = prefs.getBool(_keySwipeVolume) ?? true;
    hapticFeedback = prefs.getBool(_keyHapticFeedback) ?? true;
    persistentNotification = await NativeBridge.getQuickNotificationEnabled();

    // Sync position in case user dragged the pill directly on screen
    final nativePos = await NativeBridge.getOverlayNativePosition();
    if (nativePos.isNotEmpty) {
      pillPosition = (nativePos['pillPosition'] as String?) ?? pillPosition;
      navBottomMarginDp = (nativePos['navBottomMarginDp'] as int?) ?? navBottomMarginDp;
      edgeYPercent = ((nativePos['edgeYPercent'] as num?) ?? edgeYPercent).toDouble();
    }
  }

  Future<void> saveAndSync() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOverlayEnabled, overlayEnabled);
    await prefs.setBool(_keyHideInLandscape, hideInLandscape);
    await prefs.setBool(_keyAutoDockIdle, autoDockIdle);
    await prefs.setDouble(_keyDockOpacity, dockOpacity);
    await prefs.setDouble(_keyActiveOpacity, activeOpacity);
    await prefs.setString(_keyPillSize, pillSize);
    await prefs.setString(_keyPillPosition, pillPosition);
    await prefs.setInt(_keyNavBottomMarginDp, navBottomMarginDp);
    await prefs.setDouble(_keyEdgeYPercent, edgeYPercent);
    await prefs.setBool(_keyDoubleTapLock, doubleTapLock);
    await prefs.setBool(_keySwipeVolume, swipeVolume);
    await prefs.setBool(_keyHapticFeedback, hapticFeedback);
    await prefs.setBool(_keyPersistentNotification, persistentNotification);

    await NativeBridge.updateOverlaySettings(
      hideInLandscape: hideInLandscape,
      autoDockIdle: autoDockIdle,
      dockOpacity: dockOpacity,
      activeOpacity: activeOpacity,
      pillSize: pillSize,
      pillPosition: pillPosition,
      navBottomMarginDp: navBottomMarginDp,
      edgeYPercent: edgeYPercent,
      doubleTapLock: doubleTapLock,
      swipeVolume: swipeVolume,
      hapticFeedback: hapticFeedback,
      persistentNotification: persistentNotification,
    );
  }
}
