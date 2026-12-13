import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:button_assistant/models/app_profile.dart';
import 'package:button_assistant/models/smart_mode.dart';
import 'package:button_assistant/services/focus_stats_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.minimal.buttonassistant/channel');
  late int ackCount;
  late bool completedPending;

  setUp(() {
    ackCount = 0;
    completedPending = false;
    SharedPreferences.setMockInitialValues({});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getFocusTimerState':
          return {
            'isRunning': false,
            'endMs': 0,
            'totalSeconds': 1500,
            'remainingSeconds': 0,
            'pausedRemainingSeconds': 0,
            'isBreak': false,
            'tag': 'Deep Work',
            'completedPending': completedPending,
            'completedMinutes': 25,
            'completedWasBreak': false,
            'completedTag': 'Deep Work',
            'completedAtMs': DateTime.now().millisecondsSinceEpoch,
          };
        case 'ackFocusTimerCompleted':
          ackCount++;
          completedPending = false;
          return true;
        default:
          return null;
      }
    });
  });

  test('Pinned bench tools in PowerTools do not overwrite Home Quick Actions', () async {
    await SmartModeController.saveFavoriteActions(['lock', 'torch']);
    await SmartModeController.savePinnedBenchTools(['Torch', 'Extra Dim', 'Mute Ring']);

    final homeFavs = await SmartModeController.getFavoriteActions();
    final benchPins = await SmartModeController.getPinnedBenchTools();

    expect(homeFavs, ['lock', 'torch']);
    expect(benchPins, ['Torch', 'Extra Dim', 'Mute Ring']);
  });

  test('FocusStatsService computes streaks, 7-day cadence, tag totals, and custom tags', () async {
    final now = DateTime(2026, 12, 13, 14, 0);
    final dailyMap = <String, Map<String, dynamic>>{
      '2026-12-09': {'minutes': 30, 'sessions': 1, 'byTag': {'Coding': 30}},
      '2026-12-10': {'minutes': 50, 'sessions': 2, 'byTag': {'Coding': 50}},
      '2026-12-12': {'minutes': 25, 'sessions': 1, 'byTag': {'Study': 25}},
      '2026-12-13': {'minutes': 45, 'sessions': 2, 'byTag': {'Deep Work': 45}},
    };

    final summary = FocusStatsService.computeStreaksAndTotals(dailyMap, now: now);
    expect(summary['currentStreak'], 2); // Dec 12 + Dec 13
    expect(summary['bestStreak'], 2);
    expect(summary['totalMinutes'], 150);
    expect(summary['totalSessions'], 6);
    expect((summary['tagTotals'] as Map)['Coding'], 80);
    expect((summary['last7Days'] as List).length, 7);

    final added = await FocusStatsService.addCustomTag('Exam Prep');
    expect(added, contains('Exam Prep'));
    final removed = await FocusStatsService.removeCustomTag('Exam Prep');
    expect(removed, isNot(contains('Exam Prep')));
  });

  test('reconcileBackgroundCompletion prevents concurrent double-crediting', () async {
    completedPending = true;

    final results = await Future.wait([
      FocusStatsService.reconcileBackgroundCompletion(queueDialogForFocusScreen: true),
      FocusStatsService.reconcileBackgroundCompletion(queueDialogForFocusScreen: true),
    ]);

    expect(ackCount, 1);
    expect(results[0], isNotNull);
    expect(results[1], isNotNull); // shared future result
    final stats = await FocusStatsService.loadTodayStatsAndPrefs();
    expect(stats['sessionsToday'], 1);
    expect(stats['minutesToday'], 25);
  });

  test('AppControlProfile catalog includes virtual navigation & shade actions', () {
    final ids = kConsoleActionsCatalog.map((e) => e.id).toSet();
    expect(
      ids,
      containsAll(['nav_back', 'nav_home', 'nav_recents', 'notif_shade', 'quick_settings']),
    );
  });
}
