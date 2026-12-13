import 'package:flutter/material.dart';

class ConsoleActionMeta {
  final String id;
  final String label;
  final String shortLabel;
  final IconData icon;
  final String description;

  const ConsoleActionMeta({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.description,
  });
}

const List<ConsoleActionMeta> kConsoleActionsCatalog = [
  ConsoleActionMeta(
    id: 'lock',
    label: 'Lock Screen',
    shortLabel: 'Lock',
    icon: Icons.lock_outline_rounded,
    description: 'Locks screen via Accessibility without disabling biometrics',
  ),
  ConsoleActionMeta(
    id: 'power',
    label: 'Power Menu',
    shortLabel: 'Power',
    icon: Icons.power_settings_new_rounded,
    description: 'Opens Android power & restart dialog',
  ),
  ConsoleActionMeta(
    id: 'screenshot',
    label: 'Screenshot',
    shortLabel: 'Shot',
    icon: Icons.screenshot_rounded,
    description: 'Captures screen on Android 9+',
  ),
  ConsoleActionMeta(
    id: 'volume_down',
    label: 'Volume Down',
    shortLabel: 'Vol -',
    icon: Icons.volume_down_rounded,
    description: 'Lowers active stream volume by one step',
  ),
  ConsoleActionMeta(
    id: 'volume_up',
    label: 'Volume Up',
    shortLabel: 'Vol +',
    icon: Icons.volume_up_rounded,
    description: 'Raises active stream volume by one step',
  ),
  ConsoleActionMeta(
    id: 'volume_mute',
    label: 'Mute Toggle',
    shortLabel: 'Mute',
    icon: Icons.volume_off_outlined,
    description: 'Mutes or unmutes active audio stream',
  ),
  ConsoleActionMeta(
    id: 'volume_panel',
    label: 'System Volume Panel',
    shortLabel: 'Panel',
    icon: Icons.tune_rounded,
    description: 'Opens Android multi-stream volume panel',
  ),
  ConsoleActionMeta(
    id: 'extra_dim',
    label: 'Extra Dim',
    shortLabel: 'Dim',
    icon: Icons.brightness_4_outlined,
    description: 'Toggles calibrated low-light screen attenuation filter',
  ),
  ConsoleActionMeta(
    id: 'keep_awake',
    label: 'Keep Screen Awake',
    shortLabel: 'Awake',
    icon: Icons.visibility_outlined,
    description: 'Prevents screen sleep while active across apps',
  ),
  ConsoleActionMeta(
    id: 'flashlight',
    label: 'Flashlight',
    shortLabel: 'Torch',
    icon: Icons.flashlight_on_outlined,
    description: 'Toggles hardware camera torch',
  ),
  ConsoleActionMeta(
    id: 'pay_safe',
    label: 'Pay Safe (5m)',
    shortLabel: 'Pay Safe',
    icon: Icons.verified_user_outlined,
    description: 'Temporarily hides overlays for 5 minutes during payments',
  ),
  ConsoleActionMeta(
    id: 'hide_30m',
    label: 'Hide Pill (30m)',
    shortLabel: 'Hide 30m',
    icon: Icons.visibility_off_outlined,
    description: 'Snoozes floating pill for 30 minutes',
  ),
  ConsoleActionMeta(
    id: 'nav_back',
    label: 'Back Key',
    shortLabel: 'Back',
    icon: Icons.arrow_back_rounded,
    description: 'Performs Android system Back navigation via Accessibility',
  ),
  ConsoleActionMeta(
    id: 'nav_home',
    label: 'Home Key',
    shortLabel: 'Home',
    icon: Icons.home_outlined,
    description: 'Returns to home screen without pressing hardware buttons',
  ),
  ConsoleActionMeta(
    id: 'nav_recents',
    label: 'Recent Apps',
    shortLabel: 'Recents',
    icon: Icons.view_carousel_outlined,
    description: 'Opens Android app switcher / overview',
  ),
  ConsoleActionMeta(
    id: 'notif_shade',
    label: 'Notification Shade',
    shortLabel: 'Shade',
    icon: Icons.notifications_none_rounded,
    description: 'Pulls down the notification shade with one tap',
  ),
  ConsoleActionMeta(
    id: 'quick_settings',
    label: 'Quick Settings',
    shortLabel: 'Quick Set',
    icon: Icons.tune_rounded,
    description: 'Opens Android Quick Settings tiles panel',
  ),
];

ConsoleActionMeta actionMetaById(String id) {
  for (final a in kConsoleActionsCatalog) {
    if (a.id == id) return a;
  }
  return kConsoleActionsCatalog.first;
}

class ProfileActionEntry {
  final String id;
  final bool enabled;

  const ProfileActionEntry({required this.id, this.enabled = true});

  Map<String, dynamic> toMap() => {'id': id, 'enabled': enabled};

  factory ProfileActionEntry.fromMap(Map<dynamic, dynamic> map) {
    return ProfileActionEntry(
      id: (map['id'] as String?) ?? 'lock',
      enabled: (map['enabled'] as bool?) ?? true,
    );
  }

  ProfileActionEntry copyWith({String? id, bool? enabled}) =>
      ProfileActionEntry(id: id ?? this.id, enabled: enabled ?? this.enabled);
}

class AppControlProfile {
  static const String defaultPackage = '__default__';

  final String packageName;
  final String appName;
  final String preset; // video, navigation, reading, gaming, payment, custom, default
  final String visibilityMode; // show, hide, exclude
  final List<ProfileActionEntry> actions;
  final String pillSize; // inherit, small, medium, large
  final double activeOpacity; // -1.0 = inherit global
  final bool autoKeepAwake;
  final bool autoExtraDim;
  final double extraDimOpacity;
  final int updatedAtMs;

  const AppControlProfile({
    required this.packageName,
    required this.appName,
    this.preset = 'custom',
    this.visibilityMode = 'show',
    required this.actions,
    this.pillSize = 'inherit',
    this.activeOpacity = -1.0,
    this.autoKeepAwake = false,
    this.autoExtraDim = false,
    this.extraDimOpacity = 0.35,
    this.updatedAtMs = 0,
  });

  List<ProfileActionEntry> get enabledActions =>
      actions.where((a) => a.enabled).toList();

  Map<String, dynamic> toMap() => {
        'packageName': packageName,
        'appName': appName,
        'preset': preset,
        'visibilityMode': visibilityMode,
        'actions': actions.map((a) => a.toMap()).toList(),
        'pillSize': pillSize,
        'activeOpacity': activeOpacity,
        'autoKeepAwake': autoKeepAwake,
        'autoExtraDim': autoExtraDim,
        'extraDimOpacity': extraDimOpacity,
        'updatedAtMs': updatedAtMs,
      };

  factory AppControlProfile.fromMap(Map<dynamic, dynamic> map) {
    final rawActions = map['actions'] as List?;
    final parsed = <ProfileActionEntry>[];
    final seen = <String>{};
    if (rawActions != null) {
      for (final item in rawActions) {
        if (item is Map) {
          final entry = ProfileActionEntry.fromMap(item);
          if (seen.add(entry.id)) parsed.add(entry);
        }
      }
    }
    for (final meta in kConsoleActionsCatalog) {
      if (seen.add(meta.id)) {
        parsed.add(ProfileActionEntry(id: meta.id, enabled: false));
      }
    }
    return AppControlProfile(
      packageName: (map['packageName'] as String?) ?? '',
      appName: (map['appName'] as String?) ?? '',
      preset: (map['preset'] as String?) ?? 'custom',
      visibilityMode: (map['visibilityMode'] as String?) ?? 'show',
      actions: parsed,
      pillSize: (map['pillSize'] as String?) ?? 'inherit',
      activeOpacity: ((map['activeOpacity'] as num?) ?? -1.0).toDouble(),
      autoKeepAwake: (map['autoKeepAwake'] as bool?) ?? false,
      autoExtraDim: (map['autoExtraDim'] as bool?) ?? false,
      extraDimOpacity: ((map['extraDimOpacity'] as num?) ?? 0.35).toDouble().clamp(0.1, 0.75),
      updatedAtMs: ((map['updatedAtMs'] as num?) ?? 0).toInt(),
    );
  }

  AppControlProfile copyWith({
    String? packageName,
    String? appName,
    String? preset,
    String? visibilityMode,
    List<ProfileActionEntry>? actions,
    String? pillSize,
    double? activeOpacity,
    bool? autoKeepAwake,
    bool? autoExtraDim,
    double? extraDimOpacity,
    int? updatedAtMs,
  }) {
    return AppControlProfile(
      packageName: packageName ?? this.packageName,
      appName: appName ?? this.appName,
      preset: preset ?? this.preset,
      visibilityMode: visibilityMode ?? this.visibilityMode,
      actions: actions ?? this.actions,
      pillSize: pillSize ?? this.pillSize,
      activeOpacity: activeOpacity ?? this.activeOpacity,
      autoKeepAwake: autoKeepAwake ?? this.autoKeepAwake,
      autoExtraDim: autoExtraDim ?? this.autoExtraDim,
      extraDimOpacity: extraDimOpacity ?? this.extraDimOpacity,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  static AppControlProfile forPreset({
    required String packageName,
    required String appName,
    required String preset,
  }) {
    final enabledOrder = switch (preset) {
      'video' => ['volume_up', 'volume_down', 'extra_dim', 'keep_awake', 'screenshot', 'hide_30m'],
      'navigation' => ['keep_awake', 'volume_up', 'volume_down', 'screenshot', 'volume_panel', 'lock'],
      'reading' => ['extra_dim', 'keep_awake', 'volume_down', 'volume_up', 'screenshot', 'lock'],
      'gaming' => ['volume_up', 'volume_down', 'volume_mute', 'screenshot', 'hide_30m', 'lock'],
      'payment' => <String>[],
      _ => ['lock', 'power', 'screenshot', 'volume_down', 'volume_up', 'volume_mute', 'pay_safe', 'hide_30m'],
    };

    final list = <ProfileActionEntry>[];
    for (final id in enabledOrder) {
      list.add(ProfileActionEntry(id: id, enabled: true));
    }
    for (final meta in kConsoleActionsCatalog) {
      if (!enabledOrder.contains(meta.id)) {
        list.add(ProfileActionEntry(id: meta.id, enabled: false));
      }
    }

    return AppControlProfile(
      packageName: packageName,
      appName: appName,
      preset: preset,
      visibilityMode: preset == 'payment' ? 'exclude' : 'show',
      actions: list,
      pillSize: 'inherit',
      activeOpacity: preset == 'gaming' ? 0.55 : -1.0,
      autoKeepAwake: preset == 'navigation',
      autoExtraDim: preset == 'reading',
      extraDimOpacity: 0.35,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }
}
