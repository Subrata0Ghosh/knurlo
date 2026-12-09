import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'action_history_service.dart';
import 'native_bridge.dart';

/// Persisted Focus chronometer stats, user targets, and background completion
/// reconciliation shared across Home telemetry, Focus chronometer, and backups.
class FocusStatsService {
  static const String keyStatsDate = 'focus_stats_date';
  static const String keySessionsToday = 'focus_sessions_today';
  static const String keyMinutesToday = 'focus_minutes_today';
  static const String keySessionHistory = 'focus_session_history';

  static const String keyDailyGoalMinutes = 'focus_daily_goal_minutes';
  static const String keyShortBreakMinutes = 'focus_short_break_minutes';
  static const String keyLongBreakMinutes = 'focus_long_break_minutes';
  static const String keyDndEnabled = 'focus_dnd_enabled';
  static const String keyKeepAwake = 'focus_keep_awake';
  static const String keyCurrentTag = 'focus_current_tag';
  static const String keyPendingDialog = 'focus_pending_completion_dialog';

  static String todayKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static Future<Map<String, dynamic>> loadTodayStatsAndPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final today = todayKey();
    if (prefs.getString(keyStatsDate) != today) {
      await prefs.setString(keyStatsDate, today);
      await prefs.setInt(keySessionsToday, 0);
      await prefs.setInt(keyMinutesToday, 0);
    }

    final rawHist = prefs.getString(keySessionHistory);
    List<Map<String, dynamic>> hist = [];
    if (rawHist != null && rawHist.isNotEmpty) {
      try {
        hist = (jsonDecode(rawHist) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }

    return {
      'sessionsToday': prefs.getInt(keySessionsToday) ?? 0,
      'minutesToday': prefs.getInt(keyMinutesToday) ?? 0,
      'history': hist,
      'dailyGoalMinutes': (prefs.getInt(keyDailyGoalMinutes) ?? 120).clamp(15, 600),
      'shortBreakMinutes': (prefs.getInt(keyShortBreakMinutes) ?? 5).clamp(1, 30),
      'longBreakMinutes': (prefs.getInt(keyLongBreakMinutes) ?? 15).clamp(5, 60),
      'dndDuringFocus': prefs.getBool(keyDndEnabled) ?? false,
      'keepScreenAwake': prefs.getBool(keyKeepAwake) ?? true,
      'currentTag': prefs.getString(keyCurrentTag) ?? 'Deep Work',
    };
  }

  static Future<void> saveFocusPrefs({
    int? dailyGoalMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    bool? dndDuringFocus,
    bool? keepScreenAwake,
    String? currentTag,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (dailyGoalMinutes != null) {
      await prefs.setInt(keyDailyGoalMinutes, dailyGoalMinutes.clamp(15, 600));
    }
    if (shortBreakMinutes != null) {
      await prefs.setInt(keyShortBreakMinutes, shortBreakMinutes.clamp(1, 30));
    }
    if (longBreakMinutes != null) {
      await prefs.setInt(keyLongBreakMinutes, longBreakMinutes.clamp(5, 60));
    }
    if (dndDuringFocus != null) {
      await prefs.setBool(keyDndEnabled, dndDuringFocus);
    }
    if (keepScreenAwake != null) {
      await prefs.setBool(keyKeepAwake, keepScreenAwake);
    }
    if (currentTag != null && currentTag.isNotEmpty) {
      await prefs.setString(keyCurrentTag, currentTag);
    }
  }

  static Future<void> recordCompletedSession({
    required int minutes,
    required bool wasBreak,
    required String tag,
    int? completedAtMs,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final today = todayKey();
    if (prefs.getString(keyStatsDate) != today) {
      await prefs.setString(keyStatsDate, today);
      await prefs.setInt(keySessionsToday, 0);
      await prefs.setInt(keyMinutesToday, 0);
    }

    if (!wasBreak) {
      final sessions = (prefs.getInt(keySessionsToday) ?? 0) + 1;
      final minsTotal = (prefs.getInt(keyMinutesToday) ?? 0) + minutes;
      await prefs.setInt(keySessionsToday, sessions);
      await prefs.setInt(keyMinutesToday, minsTotal);

      List<Map<String, dynamic>> hist = [];
      final rawHist = prefs.getString(keySessionHistory);
      if (rawHist != null && rawHist.isNotEmpty) {
        try {
          hist = (jsonDecode(rawHist) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        } catch (_) {}
      }
      final when = completedAtMs != null && completedAtMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(completedAtMs)
          : DateTime.now();
      hist.insert(0, {
        'tag': tag,
        'minutes': minutes,
        'time': '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
      });
      if (hist.length > 10) {
        hist = hist.take(10).toList();
      }
      await prefs.setString(keySessionHistory, jsonEncode(hist));
    }

    await ActionHistoryService.recordEvent(
      actionName: wasBreak ? 'Break Completed' : 'Focus Session Completed',
      category: HistoryCategory.focus,
      triggerSource: TriggerSource.schedule,
      relatedRule: tag,
      details: 'Logged $minutes minutes',
    );
  }

  /// Atomically reconciles any background-completed timer into local stats and queues
  /// the completion dialog payload if triggered from outside [FocusTimerScreen].
  static Future<Map<String, dynamic>?> reconcileBackgroundCompletion({
    bool queueDialogForFocusScreen = false,
  }) async {
    final st = await NativeBridge.getFocusTimerState();
    final completedPending = (st['completedPending'] as bool?) ?? false;
    if (!completedPending) return null;

    await NativeBridge.ackFocusTimerCompleted();
    final mins = ((st['completedMinutes'] as int?) ?? 25).clamp(1, 1440);
    final wasBreak = (st['completedWasBreak'] as bool?) ?? false;
    final tag = (st['completedTag'] as String?) ?? 'Deep Work';
    final atMs = (st['completedAtMs'] as int?) ?? DateTime.now().millisecondsSinceEpoch;

    await recordCompletedSession(
      minutes: mins,
      wasBreak: wasBreak,
      tag: tag,
      completedAtMs: atMs,
    );

    final payload = {
      'minutes': mins,
      'wasBreak': wasBreak,
      'tag': tag,
      'completedAtMs': atMs,
    };
    if (queueDialogForFocusScreen) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(keyPendingDialog, jsonEncode(payload));
    }
    return payload;
  }

  static Future<Map<String, dynamic>?> consumeQueuedCompletionDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyPendingDialog);
    if (raw == null || raw.isEmpty) return null;
    await prefs.remove(keyPendingDialog);
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> exportBackupSection() async {
    final data = await loadTodayStatsAndPrefs();
    return {
      'preferences': {
        'dailyGoalMinutes': data['dailyGoalMinutes'],
        'shortBreakMinutes': data['shortBreakMinutes'],
        'longBreakMinutes': data['longBreakMinutes'],
        'dndDuringFocus': data['dndDuringFocus'],
        'keepScreenAwake': data['keepScreenAwake'],
        'currentTag': data['currentTag'],
      },
      'stats': {
        'date': todayKey(),
        'sessionsToday': data['sessionsToday'],
        'minutesToday': data['minutesToday'],
        'history': data['history'],
      },
    };
  }

  static Future<void> restoreBackupSection(Map<String, dynamic> section) async {
    final p = section['preferences'];
    if (p is Map) {
      await saveFocusPrefs(
        dailyGoalMinutes: (p['dailyGoalMinutes'] as num?)?.toInt(),
        shortBreakMinutes: (p['shortBreakMinutes'] as num?)?.toInt(),
        longBreakMinutes: (p['longBreakMinutes'] as num?)?.toInt(),
        dndDuringFocus: p['dndDuringFocus'] is bool ? p['dndDuringFocus'] == true : null,
        keepScreenAwake: p['keepScreenAwake'] is bool ? p['keepScreenAwake'] == true : null,
        currentTag: p['currentTag']?.toString(),
      );
    }
    final s = section['stats'];
    if (s is Map) {
      final prefs = await SharedPreferences.getInstance();
      if (s['date'] is String) {
        await prefs.setString(keyStatsDate, s['date'] as String);
      }
      if (s['sessionsToday'] is num) {
        await prefs.setInt(keySessionsToday, (s['sessionsToday'] as num).toInt());
      }
      if (s['minutesToday'] is num) {
        await prefs.setInt(keyMinutesToday, (s['minutesToday'] as num).toInt());
      }
      if (s['history'] is List) {
        await prefs.setString(keySessionHistory, jsonEncode(s['history']));
      }
    }
  }
}
