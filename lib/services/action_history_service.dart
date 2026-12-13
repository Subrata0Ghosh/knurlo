import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_profile.dart';
import '../models/smart_mode.dart';
import '../services/native_bridge.dart';

/// Trigger sources recorded in Action History.
class TriggerSource {
  static const String manual = 'Manual';
  static const String schedule = 'Schedule';
  static const String smartMode = 'Smart Mode';
  static const String appProfile = 'App Profile';
  static const String systemEvent = 'System Event';
}

/// Categories for filtering Action History.
class HistoryCategory {
  static const String mode = 'mode';
  static const String schedule = 'schedule';
  static const String focus = 'focus';
  static const String blocker = 'blocker';
  static const String profile = 'profile';
  static const String shield = 'shield';
  static const String wallpaper = 'wallpaper';
  static const String reliability = 'reliability';
}

class ActionHistoryEntry {
  final String id;
  final int timestampMs;
  final String actionName;
  final String category;
  final String triggerSource;
  final String relatedRule;
  final String result; // success, partial, failed, restored
  final String details;
  final bool reversible;
  final String? undoSnapshotId;
  final bool undoConsumed;

  const ActionHistoryEntry({
    required this.id,
    required this.timestampMs,
    required this.actionName,
    required this.category,
    required this.triggerSource,
    this.relatedRule = '',
    this.result = 'success',
    this.details = '',
    this.reversible = false,
    this.undoSnapshotId,
    this.undoConsumed = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestampMs': timestampMs,
        'actionName': actionName,
        'category': category,
        'triggerSource': triggerSource,
        'relatedRule': relatedRule,
        'result': result,
        'details': details,
        'reversible': reversible,
        'undoSnapshotId': undoSnapshotId,
        'undoConsumed': undoConsumed,
      };

  factory ActionHistoryEntry.fromJson(Map<String, dynamic> json) => ActionHistoryEntry(
        id: (json['id'] as String?) ?? '',
        timestampMs: ((json['timestampMs'] as num?) ?? 0).toInt(),
        actionName: (json['actionName'] as String?) ?? '',
        category: (json['category'] as String?) ?? HistoryCategory.mode,
        triggerSource: (json['triggerSource'] as String?) ?? TriggerSource.manual,
        relatedRule: (json['relatedRule'] as String?) ?? '',
        result: (json['result'] as String?) ?? 'success',
        details: (json['details'] as String?) ?? '',
        reversible: (json['reversible'] as bool?) ?? false,
        undoSnapshotId: json['undoSnapshotId'] as String?,
        undoConsumed: (json['undoConsumed'] as bool?) ?? false,
      );

  ActionHistoryEntry copyWith({bool? undoConsumed, String? result, String? details}) =>
      ActionHistoryEntry(
        id: id,
        timestampMs: timestampMs,
        actionName: actionName,
        category: category,
        triggerSource: triggerSource,
        relatedRule: relatedRule,
        result: result ?? this.result,
        details: details ?? this.details,
        reversible: reversible,
        undoSnapshotId: undoSnapshotId,
        undoConsumed: undoConsumed ?? this.undoConsumed,
      );
}

class SettingSnapshotItem {
  final String key;
  final String label;
  final dynamic originalValue;
  final dynamic appliedValue;
  final bool canVerify;

  const SettingSnapshotItem({
    required this.key,
    required this.label,
    required this.originalValue,
    required this.appliedValue,
    this.canVerify = true,
  });

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
        'originalValue': originalValue,
        'appliedValue': appliedValue,
        'canVerify': canVerify,
      };

  factory SettingSnapshotItem.fromJson(Map<String, dynamic> json) => SettingSnapshotItem(
        key: (json['key'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        originalValue: json['originalValue'],
        appliedValue: json['appliedValue'],
        canVerify: (json['canVerify'] as bool?) ?? true,
      );
}

class RestoreSnapshot {
  final String id;
  final String kind; // smart_mode, app_profile, routine
  final String label;
  final int createdAtMs;
  final List<SettingSnapshotItem> items;
  final String? activeModeName;
  final Map<String, dynamic>? previousAppProfileMap;
  final bool restored;
  final int restoredAtMs;

  const RestoreSnapshot({
    required this.id,
    required this.kind,
    required this.label,
    required this.createdAtMs,
    required this.items,
    this.activeModeName,
    this.previousAppProfileMap,
    this.restored = false,
    this.restoredAtMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'label': label,
        'createdAtMs': createdAtMs,
        'items': items.map((i) => i.toJson()).toList(),
        if (activeModeName != null) 'activeModeName': activeModeName,
        if (previousAppProfileMap != null) 'previousAppProfileMap': previousAppProfileMap,
        'restored': restored,
        'restoredAtMs': restoredAtMs,
      };

  factory RestoreSnapshot.fromJson(Map<String, dynamic> json) => RestoreSnapshot(
        id: (json['id'] as String?) ?? '',
        kind: (json['kind'] as String?) ?? 'smart_mode',
        label: (json['label'] as String?) ?? '',
        createdAtMs: ((json['createdAtMs'] as num?) ?? 0).toInt(),
        items: ((json['items'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => SettingSnapshotItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        activeModeName: json['activeModeName'] as String?,
        previousAppProfileMap: json['previousAppProfileMap'] is Map
            ? Map<String, dynamic>.from(json['previousAppProfileMap'] as Map)
            : null,
        restored: (json['restored'] as bool?) ?? false,
        restoredAtMs: ((json['restoredAtMs'] as num?) ?? 0).toInt(),
      );

  RestoreSnapshot copyWith({bool? restored, int? restoredAtMs}) => RestoreSnapshot(
        id: id,
        kind: kind,
        label: label,
        createdAtMs: createdAtMs,
        items: items,
        activeModeName: activeModeName,
        previousAppProfileMap: previousAppProfileMap,
        restored: restored ?? this.restored,
        restoredAtMs: restoredAtMs ?? this.restoredAtMs,
      );
}

class SafeRestoreReport {
  final List<String> restored;
  final List<String> skippedManual;
  final List<String> unsupported;
  final bool alreadyRestored;

  const SafeRestoreReport({
    required this.restored,
    required this.skippedManual,
    required this.unsupported,
    this.alreadyRestored = false,
  });

  bool get hasAnyChange => restored.isNotEmpty || skippedManual.isNotEmpty;
}

/// Pure compare-and-restore evaluator so unit tests can verify setting safety cleanly.
class CompareAndRestoreEvaluator {
  static bool valuesEqual(dynamic a, dynamic b) {
    if (a == b) return true;
    if (a is num && b is num) {
      return (a.toDouble() - b.toDouble()).abs() < 0.015;
    }
    return a?.toString() == b?.toString();
  }

  static String evaluateItem({
    required SettingSnapshotItem item,
    required dynamic currentValue,
  }) {
    if (!item.canVerify || item.originalValue == null) {
      return 'unsupported';
    }
    if (valuesEqual(currentValue, item.appliedValue)) {
      return 'restore';
    }
    return 'skip_manual';
  }
}

class ActionHistoryService {
  static const String _keyHistory = 'modemint_action_history_v1';
  static const String _keySnapshots = 'modemint_restore_snapshots_v1';
  static const String _keyRestoreLock = 'modemint_restore_in_progress';
  static const String _keyRetentionDays = 'modemint_history_retention_days';
  static const int maxHistoryEntries = 200;
  static const int maxSnapshots = 40;
  static int _idSeq = 0;

  static String _newId() =>
      '${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecond}_${_idSeq++}';

  static Future<int> getRetentionDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyRetentionDays) ?? 30;
  }

  static Future<void> setRetentionDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyRetentionDays, days.clamp(7, 365));
    await _pruneOldEntries();
  }

  static Future<List<ActionHistoryEntry>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => ActionHistoryEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      list.sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveHistory(List<ActionHistoryEntry> list) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(list.take(maxHistoryEntries).map((e) => e.toJson()).toList());
    await prefs.setString(_keyHistory, encoded);
  }

  static Future<void> _pruneOldEntries() async {
    final days = await getRetentionDays();
    final cutoffMs = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final current = await getHistory();
    final filtered = current.where((e) => e.timestampMs >= cutoffMs).toList();
    if (filtered.length != current.length) {
      await _saveHistory(filtered);
    }
  }

  static Future<ActionHistoryEntry> recordEvent({
    required String actionName,
    required String category,
    required String triggerSource,
    String relatedRule = '',
    String result = 'success',
    String details = '',
    bool reversible = false,
    String? undoSnapshotId,
  }) async {
    final entry = ActionHistoryEntry(
      id: _newId(),
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      actionName: actionName,
      category: category,
      triggerSource: triggerSource,
      relatedRule: relatedRule,
      result: result,
      details: details,
      reversible: reversible,
      undoSnapshotId: undoSnapshotId,
    );
    final list = await getHistory();
    final updated = [entry, ...list].take(maxHistoryEntries).toList();
    await _saveHistory(updated);
    await _pruneOldEntries();
    return entry;
  }

  static Future<void> clearAllHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyHistory);
    // Remove already-restored snapshots while preserving pending active mode snapshots for safety.
    final snaps = await _getSnapshots();
    final pendingOnly = snaps.where((s) => !s.restored).toList();
    await _saveSnapshots(pendingOnly);
  }

  static Future<List<RestoreSnapshot>> _getSnapshots() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySnapshots);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => RestoreSnapshot.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveSnapshots(List<RestoreSnapshot> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keySnapshots,
      jsonEncode(list.take(maxSnapshots).map((e) => e.toJson()).toList()),
    );
  }

  static Future<RestoreSnapshot?> getLatestPendingModeSnapshot(String modeName) async {
    final snaps = await _getSnapshots();
    for (final s in snaps) {
      if (!s.restored && s.kind == 'smart_mode' && s.activeModeName == modeName) {
        return s;
      }
    }
    return null;
  }

  static Future<String> saveRestoreSnapshot({
    required String kind,
    required String label,
    required List<SettingSnapshotItem> items,
    String? activeModeName,
    Map<String, dynamic>? previousAppProfileMap,
  }) async {
    final id = _newId();
    final snap = RestoreSnapshot(
      id: id,
      kind: kind,
      label: label,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      items: items,
      activeModeName: activeModeName,
      previousAppProfileMap: previousAppProfileMap,
    );
    final list = await _getSnapshots();
    await _saveSnapshots([snap, ...list]);
    return id;
  }

  /// Captures baseline device & rule settings BEFORE a routine modifies them.
  static Future<Map<String, dynamic>> captureSystemBaseline() async {
    final perms = await NativeBridge.checkPermissions();
    final ringer = await NativeBridge.getRingerMode();
    final dim = await NativeBridge.getExtraDimSettings();
    final keepAwake = await NativeBridge.getKeepScreenOnState();
    final shorts = await NativeBridge.getShortsConfig();
    final blocker = await NativeBridge.getAppBlockerConfig();
    final pay = await NativeBridge.getPaymentShieldConfig();

    return {
      'overlayEnabled': perms['serviceRunning'] ?? false,
      'ringerMode': ringer,
      'extraDimEnabled': (dim['enabled'] as bool?) ?? false,
      'extraDimOpacity': ((dim['opacity'] as num?) ?? 0.35).toDouble(),
      'keepAwake': keepAwake,
      'shortsMode': (shorts['mode'] as String?) ?? 'off',
      'appBlockerEnabled': (blocker['enabled'] as bool?) ?? false,
      'appBlockerStrictNow': (blocker['strictNow'] as bool?) ?? false,
      'paymentAutoHide': (pay['autoHideOverlay'] as bool?) ?? true,
    };
  }

  /// Recovers cleanly if the app crashed or was killed mid-restoration.
  static Future<void> recoverInterruptedRestoreIfAny() async {
    final prefs = await SharedPreferences.getInstance();
    final interruptedId = prefs.getString(_keyRestoreLock);
    if (interruptedId != null && interruptedId.isNotEmpty) {
      await prefs.remove(_keyRestoreLock);
      final snaps = await _getSnapshots();
      final idx = snaps.indexWhere((s) => s.id == interruptedId);
      if (idx >= 0 && !snaps[idx].restored) {
        await restoreSnapshotById(interruptedId, triggerSource: TriggerSource.systemEvent);
      }
    }
  }

  /// Compare-and-restore: restores settings ONLY if the current system value
  /// still matches what Knurlo applied. User manual changes are never overwritten.
  static Future<SafeRestoreReport> restoreSnapshotById(
    String snapshotId, {
    String triggerSource = TriggerSource.manual,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final activeLock = prefs.getString(_keyRestoreLock);
    if (activeLock == snapshotId) {
      return const SafeRestoreReport(
        restored: [],
        skippedManual: [],
        unsupported: [],
        alreadyRestored: true,
      );
    }

    final snaps = await _getSnapshots();
    final idx = snaps.indexWhere((s) => s.id == snapshotId);
    if (idx < 0) {
      return const SafeRestoreReport(
        restored: [],
        skippedManual: [],
        unsupported: ['Snapshot no longer available'],
      );
    }

    final snap = snaps[idx];
    if (snap.restored) {
      return const SafeRestoreReport(
        restored: [],
        skippedManual: [],
        unsupported: [],
        alreadyRestored: true,
      );
    }

    await prefs.setString(_keyRestoreLock, snapshotId);

    final restored = <String>[];
    final skippedManual = <String>[];
    final unsupported = <String>[];

    try {
      if (snap.kind == 'app_profile') {
        final prevMap = snap.previousAppProfileMap;
        if (prevMap != null) {
          await NativeBridge.saveAppProfile(prevMap);
          restored.add('Restored previous profile for ${snap.label}');
        } else {
          final pkg = snap.activeModeName ?? '';
          if (pkg.isNotEmpty && pkg != AppControlProfile.defaultPackage) {
            await NativeBridge.deleteAppProfile(pkg);
            restored.add('Removed newly created profile for ${snap.label}');
          } else {
            unsupported.add('Previous profile snapshot missing');
          }
        }
      }

      if (snap.items.isNotEmpty) {
        final current = await captureSystemBaseline();
        final shortsCfg = await NativeBridge.getShortsConfig();
        final blockerCfg = await NativeBridge.getAppBlockerConfig();

        for (final item in snap.items) {
          final currentVal = current[item.key];
          final decision = CompareAndRestoreEvaluator.evaluateItem(
            item: item,
            currentValue: currentVal,
          );

          if (decision == 'unsupported') {
            unsupported.add('${item.label}: cannot verify prior value');
            continue;
          }
          if (decision == 'skip_manual') {
            skippedManual.add('${item.label}: preserved your newer manual change');
            continue;
          }

          switch (item.key) {
            case 'ringerMode':
              final orig = (item.originalValue as num?)?.toInt();
              if (orig != null) {
                final ok = await NativeBridge.setRingerMode(orig);
                if (ok) {
                  restored.add('${item.label} restored');
                } else {
                  unsupported.add('${item.label}: DND access missing');
                }
              }
              break;
            case 'extraDimEnabled':
              final origOn = (item.originalValue as bool?) ?? false;
              final origOp = (current['extraDimOpacity'] as num?)?.toDouble() ?? 0.35;
              await NativeBridge.setExtraDim(enable: origOn, opacity: origOp);
              restored.add('${item.label} restored (${origOn ? "ON" : "OFF"})');
              break;
            case 'keepAwake':
              final origAwake = (item.originalValue as bool?) ?? false;
              await NativeBridge.setKeepScreenOn(origAwake);
              restored.add('${item.label} restored (${origAwake ? "ON" : "OFF"})');
              break;
            case 'overlayEnabled':
              final origOv = (item.originalValue as bool?) ?? false;
              await NativeBridge.setOverlayServiceEnabled(origOv);
              restored.add('${item.label} restored (${origOv ? "ON" : "OFF"})');
              break;
            case 'shortsMode':
              final origMode = (item.originalValue as String?) ?? 'off';
              await NativeBridge.saveShortsConfig(
                mode: origMode,
                dailyLimit: (shortsCfg['dailyLimit'] as int?) ?? 10,
                youtubeShorts: (shortsCfg['youtubeShorts'] as bool?) ?? true,
                instagramReels: (shortsCfg['instagramReels'] as bool?) ?? true,
                facebookReels: (shortsCfg['facebookReels'] as bool?) ?? true,
                snapchatSpotlight: (shortsCfg['snapchatSpotlight'] as bool?) ?? false,
                dedicatedShortApps: (shortsCfg['dedicatedShortApps'] as bool?) ?? true,
                customShortApps: List<String>.from((shortsCfg['customShortApps'] as List?) ?? []),
              );
              restored.add('${item.label} restored ($origMode)');
              break;
            case 'appBlockerEnabled':
              final strictCfg = await NativeBridge.getStrictLockConfig();
              if ((strictCfg['isActive'] as bool?) == true && (item.originalValue as bool?) == false) {
                unsupported.add('${item.label}: kept locked by Strict Focus Lock');
              } else {
                await NativeBridge.saveAppBlockerConfig(
                  enabled: (item.originalValue as bool?) ?? false,
                  strictNow: (blockerCfg['strictNow'] as bool?) ?? false,
                  blockedPackages: List<String>.from((blockerCfg['blockedPackages'] as List?) ?? []),
                  schedules: List<Map<String, dynamic>>.from(
                    ((blockerCfg['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                  ),
                );
                restored.add('${item.label} restored');
              }
              break;
            case 'appBlockerStrictNow':
              final strictCfg = await NativeBridge.getStrictLockConfig();
              if ((strictCfg['isActive'] as bool?) == true && (item.originalValue as bool?) == false) {
                unsupported.add('${item.label}: kept locked by Strict Focus Lock');
              } else {
                final latestBlocker = await NativeBridge.getAppBlockerConfig();
                await NativeBridge.saveAppBlockerConfig(
                  enabled: (latestBlocker['enabled'] as bool?) ?? false,
                  strictNow: (item.originalValue as bool?) ?? false,
                  blockedPackages: List<String>.from((latestBlocker['blockedPackages'] as List?) ?? []),
                  schedules: List<Map<String, dynamic>>.from(
                    ((latestBlocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                  ),
                );
                restored.add('${item.label} restored');
              }
              break;
            default:
              unsupported.add('${item.label}: no restore handler');
          }
        }
      }

      if (snap.kind == 'smart_mode') {
        final activeMode = await SmartModeController.getActiveMode();
        if (activeMode?.name == snap.activeModeName) {
          await prefs.remove('modemint_active_mode');
        }
      }

      snaps[idx] = snap.copyWith(
        restored: true,
        restoredAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _saveSnapshots(snaps);

      // Mark matching history item undoConsumed cleanly.
      final history = await getHistory();
      final updatedHistory = history.map((h) {
        if (h.undoSnapshotId == snapshotId) {
          return h.copyWith(undoConsumed: true);
        }
        return h;
      }).toList();
      await _saveHistory(updatedHistory);

      final detailParts = <String>[];
      if (restored.isNotEmpty) detailParts.add('Restored: ${restored.join("; ")}');
      if (skippedManual.isNotEmpty) detailParts.add('Preserved manual: ${skippedManual.join("; ")}');
      if (unsupported.isNotEmpty) detailParts.add('Not reverted: ${unsupported.join("; ")}');

      await recordEvent(
        actionName: 'Restored ${snap.label}',
        category: snap.kind == 'app_profile' ? HistoryCategory.profile : HistoryCategory.mode,
        triggerSource: triggerSource,
        relatedRule: snap.label,
        result: restored.isNotEmpty ? 'restored' : 'partial',
        details: detailParts.join(' • '),
        reversible: false,
      );

      return SafeRestoreReport(
        restored: restored,
        skippedManual: skippedManual,
        unsupported: unsupported,
      );
    } finally {
      await prefs.remove(_keyRestoreLock);
    }
  }
}
