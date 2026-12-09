import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:button_assistant/screens/focus_timer_screen.dart';
import 'package:button_assistant/services/focus_stats_service.dart';
import 'package:button_assistant/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.minimal.buttonassistant/channel');

  late Map<String, dynamic> mockTimerState;
  late bool mockNotifAllowed;
  late List<String> calls;

  setUp(() {
    calls = [];
    mockNotifAllowed = true;
    mockTimerState = {
      'isRunning': false,
      'endMs': 0,
      'totalSeconds': 25 * 60,
      'remainingSeconds': 0,
      'pausedRemainingSeconds': 0,
      'isBreak': false,
      'tag': 'Deep Work',
      'completedPending': false,
      'completedMinutes': 25,
      'completedWasBreak': false,
      'completedTag': 'Deep Work',
      'completedAtMs': 0,
    };

    SharedPreferences.setMockInitialValues({});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'checkPermissions':
          return {
            'accessibility': true,
            'overlay': true,
            'notification': mockNotifAllowed,
            'usageStats': false,
            'batteryOptimization': true,
            'dndAccess': true,
            'serviceRunning': false,
          };
        case 'getStrictLockConfig':
          return {
            'isActive': false,
            'untilMs': 0,
            'remainingSeconds': 0,
            'blockUninstall': true,
            'deviceAdminActive': false,
          };
        case 'getFocusTimerState':
          return Map<String, dynamic>.from(mockTimerState);
        case 'ackFocusTimerCompleted':
          mockTimerState['completedPending'] = false;
          return true;
        case 'scheduleFocusTimer':
          final rem = (call.arguments['remainingSeconds'] as int?) ?? 1500;
          return DateTime.now().millisecondsSinceEpoch + rem * 1000;
        case 'pauseFocusTimer':
        case 'resetFocusTimer':
        case 'setKeepScreenOn':
          return true;
        default:
          return null;
      }
    });
  });

  test('FocusStatsService saves prefs and round-trips backup JSON', () async {
    await FocusStatsService.saveFocusPrefs(
      dailyGoalMinutes: 180,
      shortBreakMinutes: 8,
      longBreakMinutes: 20,
      dndDuringFocus: true,
      keepScreenAwake: false,
      currentTag: 'Coding',
    );
    await FocusStatsService.recordCompletedSession(
      minutes: 25,
      wasBreak: false,
      tag: 'Coding',
    );

    final backup = await FocusStatsService.exportBackupSection();
    expect(backup['preferences']['dailyGoalMinutes'], 180);
    expect(backup['preferences']['shortBreakMinutes'], 8);
    expect(backup['preferences']['longBreakMinutes'], 20);
    expect(backup['preferences']['dndDuringFocus'], true);
    expect(backup['preferences']['keepScreenAwake'], false);
    expect(backup['preferences']['currentTag'], 'Coding');
    expect(backup['stats']['sessionsToday'], 1);
    expect(backup['stats']['minutesToday'], 25);

    SharedPreferences.setMockInitialValues({});
    await FocusStatsService.restoreBackupSection(backup);
    final loaded = await FocusStatsService.loadTodayStatsAndPrefs();
    expect(loaded['dailyGoalMinutes'], 180);
    expect(loaded['shortBreakMinutes'], 8);
    expect(loaded['longBreakMinutes'], 20);
    expect(loaded['dndDuringFocus'], true);
    expect(loaded['keepScreenAwake'], false);
    expect(loaded['currentTag'], 'Coding');
    expect(loaded['sessionsToday'], 1);
    expect(loaded['minutesToday'], 25);
  });

  test('reconcileBackgroundCompletion credits stats once and queues dialog', () async {
    mockTimerState['completedPending'] = true;
    mockTimerState['completedMinutes'] = 30;
    mockTimerState['completedWasBreak'] = false;
    mockTimerState['completedTag'] = 'Study';
    mockTimerState['completedAtMs'] = DateTime.now().millisecondsSinceEpoch;

    final first = await FocusStatsService.reconcileBackgroundCompletion(
      queueDialogForFocusScreen: true,
    );
    expect(first, isNotNull);
    expect(first!['minutes'], 30);
    expect(calls, contains('ackFocusTimerCompleted'));

    // Subsequent reconcile should not double-credit
    final second = await FocusStatsService.reconcileBackgroundCompletion(
      queueDialogForFocusScreen: true,
    );
    expect(second, isNull);

    final stats = await FocusStatsService.loadTodayStatsAndPrefs();
    expect(stats['sessionsToday'], 1);
    expect(stats['minutesToday'], 30);

    final queued = await FocusStatsService.consumeQueuedCompletionDialog();
    expect(queued?['tag'], 'Study');
    expect(await FocusStatsService.consumeQueuedCompletionDialog(), isNull);
  });

  testWidgets('FocusTimerScreen restores running background timer and shows notification warning when denied',
      (WidgetTester tester) async {
    mockNotifAllowed = false;
    final endMs = DateTime.now().millisecondsSinceEpoch + 410 * 1000;
    mockTimerState = {
      'isRunning': true,
      'endMs': endMs,
      'totalSeconds': 25 * 60,
      'remainingSeconds': 410,
      'pausedRemainingSeconds': 0,
      'isBreak': false,
      'tag': 'Coding',
      'completedPending': false,
    };

    final tc = ThemeController();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: FocusTimerScreen(themeController: tc),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Pause Focus'), findsOneWidget);
    expect(find.text('06:50'), findsOneWidget);
    expect(find.text('Coding'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.textContaining('Notifications are off'),
      250.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(
      find.textContaining('Notifications are off'),
      findsOneWidget,
    );
  });
}
