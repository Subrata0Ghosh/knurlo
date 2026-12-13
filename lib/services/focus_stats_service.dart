import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'action_history_service.dart';
import 'native_bridge.dart';

/// Persisted Focus chronometer stats, multi-day streaks, custom tags, user targets,
/// and background completion reconciliation shared across Home, Focus, and backups.
class FocusStatsService {
  static const String keyStatsDate = 'focus_stats_date';
  static const String keySessionsToday = 'focus_sessions_today';
  static const String keyMinutesToday = 'focus_minutes_today';
  static const String keySessionHistory = 'focus_session_history';
  static const String keyDailyHistory = 'focus_daily_history_v1';
  static const String keyCustomTags = 'focus_custom_tags_v1';
  static const String keyAutoStartBreak = 'focus_auto_start_break';

  static const String keyDailyGoalMinutes = 'focus_daily_goal_minutes';
  static const String keyShortBreakMinutes = 'focus_short_break_minutes';
  static const String keyLongBreakMinutes = 'focus_long_break_minutes';
  static const String keyDndEnabled = 'focus_dnd_enabled';
  static const String keyKeepAwake = 'focus_keep_awake';
  static const String keyCurrentTag = 'focus_current_tag';
  static const String keyPendingDialog = 'focus_pending_completion_dialog';

  static const List<String> defaultTags = [
    'Deep Work',
    'Study',
    'Reading',
    'Coding',
    'Creative',
  ];

  static Future<Map<String, dynamic>?>? _reconcileInFlight;

  static String todayKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static Future<List<String>> getTags() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getStringList(keyCustomTags) ?? const [];
    final merged = <String>[...defaultTags];
    for (final t in custom) {
      final trimmed = t.trim();
      if (trimmed.isNotEmpty && !merged.contains(trimmed)) {
        merged.add(trimmed);
      }
    }
    return merged;
  }

  static Future<List<String>> addCustomTag(String tag) async {
    final clean = tag.trim();
    if (clean.isEmpty) return getTags();
    final prefs = await SharedPreferences.getInstance();
    final custom = List<String>.from(prefs.getStringList(keyCustomTags) ?? const []);
    if (!defaultTags.contains(clean) && !custom.contains(clean)) {
      custom.add(clean);
      await prefs.setStringList(keyCustomTags, custom);
    }
    return getTags();
  }

  static Future<List<String>> removeCustomTag(String tag) async {
    final prefs = await SharedPreferences.getInstance();
    final custom = List<String>.from(prefs.getStringList(keyCustomTags) ?? const []);
    custom.remove(tag);
    await prefs.setStringList(keyCustomTags, custom);
    if (prefs.getString(keyCurrentTag) == tag) {
      await prefs.setString(keyCurrentTag, defaultTags.first);
    }
    return getTags();
  }

  static Future<Map<String, Map<String, dynamic>>> _loadDailyMap(SharedPreferences prefs) async {
    final raw = prefs.getString(keyDailyHistory);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, Map<String, dynamic>>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          out[entry.key.toString()] = Map<String, dynamic>.from(entry.value as Map);
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Map<String, dynamic> computeStreaksAndTotals(
    Map<String, Map<String, dynamic>> dailyMap, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final todayStr = todayKey(ref);
    final yesterdayStr = todayKey(ref.subtract(const Duration(days: 1)));

    int totalMinutes = 0;
    int totalSessions = 0;
    final tagTotals = <String, int>{};
    final activeDates = <String>{};

    for (final e in dailyMap.entries) {
      final mins = (e.value['minutes'] as num?)?.toInt() ?? 0;
      final sess = (e.value['sessions'] as num?)?.toInt() ?? 0;
      if (mins > 0 || sess > 0) {
        activeDates.add(e.key);
        totalMinutes += mins;
        totalSessions += sess;
      }
      final byTag = e.value['byTag'];
      if (byTag is Map) {
        for (final te in byTag.entries) {
          final m = (te.value as num?)?.toInt() ?? 0;
          if (m > 0) {
            final tKey = te.key.toString();
            tagTotals[tKey] = (tagTotals[tKey] ?? 0) + m;
          }
        }
      }
    }

    int currentStreak = 0;
    DateTime? cursor;
    if (activeDates.contains(todayStr)) {
      cursor = DateTime(ref.year, ref.month, ref.day);
    } else if (activeDates.contains(yesterdayStr)) {
      final y = ref.subtract(const Duration(days: 1));
      cursor = DateTime(y.year, y.month, y.day);
    }
    while (cursor != null && activeDates.contains(todayKey(cursor))) {
      currentStreak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final sortedDates = activeDates.toList()..sort();
    int bestStreak = 0;
    int run = 0;
    DateTime? prevDate;
    for (final dStr in sortedDates) {
      final parsed = DateTime.tryParse(dStr);
      if (parsed == null) continue;
      if (prevDate != null && parsed.difference(prevDate).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > bestStreak) bestStreak = run;
      prevDate = parsed;
    }

    const shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final last7Days = <Map<String, dynamic>>[];
    for (int i = 6; i >= 0; i--) {
      final d = DateTime(ref.year, ref.month, ref.day).subtract(Duration(days: i));
      final key = todayKey(d);
      final dayEntry = dailyMap[key];
      last7Days.add({
        'date': key,
        'dayShort': shortDays[d.weekday - 1],
        'minutes': (dayEntry?['minutes'] as num?)?.toInt() ?? 0,
        'sessions': (dayEntry?['sessions'] as num?)?.toInt() ?? 0,
        'isToday': i == 0,
      });
    }

    return {
      'currentStreak': currentStreak,
      'bestStreak': bestStreak,
      'totalMinutes': totalMinutes,
      'totalSessions': totalSessions,
      'tagTotals': tagTotals,
      'last7Days': last7Days,
    };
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

    final dailyMap = await _loadDailyMap(prefs);
    final sessionsToday = prefs.getInt(keySessionsToday) ?? 0;
    final minutesToday = prefs.getInt(keyMinutesToday) ?? 0;
    // Backfill today's entry in dailyMap if missing so streaks reflect today immediately.
    if ((sessionsToday > 0 || minutesToday > 0) && !dailyMap.containsKey(today)) {
      dailyMap[today] = {'minutes': minutesToday, 'sessions': sessionsToday, 'byTag': <String, int>{}};
    }
    final summary = computeStreaksAndTotals(dailyMap);
    final tags = await getTags();

    return {
      'sessionsToday': sessionsToday,
      'minutesToday': minutesToday,
      'history': hist,
      'dailyGoalMinutes': (prefs.getInt(keyDailyGoalMinutes) ?? 120).clamp(15, 600),
      'shortBreakMinutes': (prefs.getInt(keyShortBreakMinutes) ?? 5).clamp(1, 30),
      'longBreakMinutes': (prefs.getInt(keyLongBreakMinutes) ?? 15).clamp(5, 60),
      'dndDuringFocus': prefs.getBool(keyDndEnabled) ?? false,
      'keepScreenAwake': prefs.getBool(keyKeepAwake) ?? true,
      'autoStartBreak': prefs.getBool(keyAutoStartBreak) ?? false,
      'currentTag': prefs.getString(keyCurrentTag) ?? 'Deep Work',
      'tags': tags,
      'currentStreak': summary['currentStreak'],
      'bestStreak': summary['bestStreak'],
      'totalMinutes': summary['totalMinutes'],
      'totalSessions': summary['totalSessions'],
      'tagTotals': summary['tagTotals'],
      'last7Days': summary['last7Days'],
    };
  }

  static Future<void> saveFocusPrefs({
    int? dailyGoalMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    bool? dndDuringFocus,
    bool? keepScreenAwake,
    bool? autoStartBreak,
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
    if (autoStartBreak != null) {
      await prefs.setBool(keyAutoStartBreak, autoStartBreak);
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
      final dayKey = todayKey(when);
      hist.insert(0, {
        'tag': tag,
        'minutes': minutes,
        'time': '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
      });
      if (hist.length > 20) {
        hist = hist.take(20).toList();
      }
      await prefs.setString(keySessionHistory, jsonEncode(hist));

      // Persist multi-day daily summary (rolling 90 days)
      final dailyMap = await _loadDailyMap(prefs);
      final existing = dailyMap[dayKey] ?? {'minutes': 0, 'sessions': 0, 'byTag': <String, int>{}};
      final byTag = existing['byTag'] is Map
          ? Map<String, int>.from(
              (existing['byTag'] as Map).map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
            )
          : <String, int>{};
      byTag[tag] = (byTag[tag] ?? 0) + minutes;
      dailyMap[dayKey] = {
        'minutes': ((existing['minutes'] as num?)?.toInt() ?? 0) + minutes,
        'sessions': ((existing['sessions'] as num?)?.toInt() ?? 0) + 1,
        'byTag': byTag,
      };
      if (dailyMap.length > 90) {
        final keys = dailyMap.keys.toList()..sort();
        for (final oldKey in keys.take(dailyMap.length - 90)) {
          dailyMap.remove(oldKey);
        }
      }
      await prefs.setString(keyDailyHistory, jsonEncode(dailyMap));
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
  }) {
    final existing = _reconcileInFlight;
    if (existing != null) return existing;
    final completer = Completer<Map<String, dynamic>?>();
    final future = completer.future;
    _reconcileInFlight = future;
    _reconcileBackgroundCompletionImpl(
      queueDialogForFocusScreen: queueDialogForFocusScreen,
    ).then(
      (res) {
        if (identical(_reconcileInFlight, future)) {
          _reconcileInFlight = null;
        }
        completer.complete(res);
      },
      onError: (Object err, StackTrace st) {
        if (identical(_reconcileInFlight, future)) {
          _reconcileInFlight = null;
        }
        completer.completeError(err, st);
      },
    );
    return future;
  }

  static Future<Map<String, dynamic>?> _reconcileBackgroundCompletionImpl({
    required bool queueDialogForFocusScreen,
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
    final prefs = await SharedPreferences.getInstance();
    final dailyMap = await _loadDailyMap(prefs);
    return {
      'preferences': {
        'dailyGoalMinutes': data['dailyGoalMinutes'],
        'shortBreakMinutes': data['shortBreakMinutes'],
        'longBreakMinutes': data['longBreakMinutes'],
        'dndDuringFocus': data['dndDuringFocus'],
        'keepScreenAwake': data['keepScreenAwake'],
        'autoStartBreak': data['autoStartBreak'],
        'currentTag': data['currentTag'],
        'customTags': prefs.getStringList(keyCustomTags) ?? const <String>[],
      },
      'stats': {
        'date': todayKey(),
        'sessionsToday': data['sessionsToday'],
        'minutesToday': data['minutesToday'],
        'history': data['history'],
        'dailyHistory': dailyMap,
      },
    };
  }

  static Future<void> restoreBackupSection(Map<String, dynamic> section) async {
    final p = section['preferences'];
    final prefs = await SharedPreferences.getInstance();
    if (p is Map) {
      if (p['customTags'] is List) {
        await prefs.setStringList(
          keyCustomTags,
          List<String>.from((p['customTags'] as List).map((e) => e.toString())),
        );
      }
      await saveFocusPrefs(
        dailyGoalMinutes: (p['dailyGoalMinutes'] as num?)?.toInt(),
        shortBreakMinutes: (p['shortBreakMinutes'] as num?)?.toInt(),
        longBreakMinutes: (p['longBreakMinutes'] as num?)?.toInt(),
        dndDuringFocus: p['dndDuringFocus'] is bool ? p['dndDuringFocus'] == true : null,
        keepScreenAwake: p['keepScreenAwake'] is bool ? p['keepScreenAwake'] == true : null,
        autoStartBreak: p['autoStartBreak'] is bool ? p['autoStartBreak'] == true : null,
        currentTag: p['currentTag']?.toString(),
      );
    }
    final s = section['stats'];
    if (s is Map) {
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
      if (s['dailyHistory'] is Map) {
        await prefs.setString(keyDailyHistory, jsonEncode(s['dailyHistory']));
      }
    }
  }
}
