import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:button_assistant/models/app_profile.dart';
import 'package:button_assistant/models/smart_mode.dart';
import 'package:button_assistant/screens/action_history_screen.dart';
import 'package:button_assistant/screens/app_profiles_screen.dart';
import 'package:button_assistant/screens/diagnostics_screen.dart';
import 'package:button_assistant/screens/splash_screen.dart';
import 'package:button_assistant/services/action_history_service.dart';
import 'package:button_assistant/theme/app_theme.dart';
import 'package:button_assistant/widgets/modemint_components.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> deviceState;
  late List<Map<String, dynamic>> savedProfiles;
  late bool contextProfilesEnabled;
  late bool a11yGranted;
  late bool a11yRunning;
  late bool overlayGranted;
  late bool strictLockActive;
  final calledMethods = <String>[];

  setUp(() {
    calledMethods.clear();
    SharedPreferences.setMockInitialValues({});
    contextProfilesEnabled = true;
    a11yGranted = true;
    a11yRunning = true;
    overlayGranted = true;
    strictLockActive = false;

    savedProfiles = [
      AppControlProfile.forPreset(
        packageName: 'com.google.android.youtube',
        appName: 'YouTube',
        preset: 'video',
      ).toMap(),
    ];

    deviceState = {
      'ringerMode': 2,
      'keepAwake': false,
      'extraDimEnabled': false,
      'extraDimOpacity': 0.35,
      'shortsMode': 'off',
      'appBlockerEnabled': false,
      'appBlockerStrictNow': false,
      'serviceRunning': false,
      'paymentAutoHide': true,
      'isManualPaused': false,
    };

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.minimal.buttonassistant/channel'),
      (MethodCall call) async {
        calledMethods.add(call.method);
        switch (call.method) {
          case 'checkPermissions':
            return {
              'accessibility': a11yGranted,
              'accessibilityRunning': a11yRunning,
              'overlay': overlayGranted,
              'notification': true,
              'usageStats': true,
              'batteryOptimization': true,
              'dndAccess': true,
              'serviceRunning': deviceState['serviceRunning'],
              'notificationEnabled': true,
              'paymentPaused': deviceState['isManualPaused'],
              'strictLockActive': strictLockActive,
              'deviceAdminActive': false,
            };
          case 'getRingerMode':
            return deviceState['ringerMode'];
          case 'setRingerMode':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['ringerMode'] = args['mode'] as int;
            return true;
          case 'getKeepScreenOnState':
            return deviceState['keepAwake'];
          case 'setKeepScreenOn':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['keepAwake'] = (args['keepOn'] ?? args['enable']) == true;
            return true;
          case 'getExtraDimSettings':
            return {
              'enabled': deviceState['extraDimEnabled'],
              'opacity': deviceState['extraDimOpacity'],
            };
          case 'setExtraDim':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['extraDimEnabled'] = args['enable'] == true;
            deviceState['extraDimOpacity'] = (args['opacity'] as num?)?.toDouble() ?? 0.35;
            return true;
          case 'getShortsConfig':
            return {
              'mode': deviceState['shortsMode'],
              'dailyLimit': 10,
              'countToday': 0,
              'youtubeShorts': true,
              'instagramReels': true,
              'facebookReels': true,
              'snapchatSpotlight': false,
              'dedicatedShortApps': true,
              'customShortApps': <String>[],
            };
          case 'saveShortsConfig':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['shortsMode'] = args['mode'] as String;
            return true;
          case 'getAppBlockerConfig':
            return {
              'enabled': deviceState['appBlockerEnabled'],
              'strictNow': deviceState['appBlockerStrictNow'],
              'blockedPackages': <String>['com.instagram.android'],
              'schedules': <Map<String, dynamic>>[],
            };
          case 'saveAppBlockerConfig':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['appBlockerEnabled'] = args['enabled'] == true;
            deviceState['appBlockerStrictNow'] = args['strictNow'] == true;
            return true;
          case 'getPaymentShieldConfig':
            return {
              'autoHideOverlay': deviceState['paymentAutoHide'],
              'autoPauseAccessibility': false,
              'customPackages': <String>[],
              'isManualPaused': deviceState['isManualPaused'],
              'pausedRemainingSeconds': (deviceState['isManualPaused'] == true) ? 300 : 0,
            };
          case 'savePaymentShieldConfig':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['paymentAutoHide'] = args['autoHideOverlay'] == true;
            return true;
          case 'pauseForPayment':
            deviceState['isManualPaused'] = true;
            return true;
          case 'resumeFromPayment':
            deviceState['isManualPaused'] = false;
            return true;
          case 'setOverlayServiceEnabled':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            deviceState['serviceRunning'] = args['enable'] == true;
            return true;
          case 'getStrictLockConfig':
            return {
              'isActive': strictLockActive,
              'untilMs': strictLockActive ? 9999999999999 : 0,
              'remainingSeconds': strictLockActive ? 1200 : 0,
              'blockUninstall': true,
              'deviceAdminActive': false,
            };
          case 'getInstalledApps':
            return [
              {
                'packageName': 'com.google.android.youtube',
                'appName': 'YouTube',
                'isSocial': false,
                'isPayment': false,
                'icon': '',
              },
              {
                'packageName': 'com.google.android.apps.maps',
                'appName': 'Google Maps',
                'isSocial': false,
                'isPayment': false,
                'icon': '',
              },
              {
                'packageName': 'com.phonepe.app',
                'appName': 'PhonePe',
                'isSocial': false,
                'isPayment': true,
                'icon': '',
              },
            ];
          case 'getAppIcons':
            return <String, String>{};
          case 'getAppProfilesConfig':
            return {
              'enabled': contextProfilesEnabled,
              'defaultProfile': AppControlProfile.forPreset(
                packageName: AppControlProfile.defaultPackage,
                appName: 'Default Console Layout',
                preset: 'custom',
              ).toMap(),
              'profiles': savedProfiles,
              'activeForegroundPkg': 'com.google.android.youtube',
              'activeProfileSource': 'app_profile',
            };
          case 'setContextProfilesEnabled':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            contextProfilesEnabled = args['enabled'] == true;
            return true;
          case 'saveAppProfile':
            final prof = Map<String, dynamic>.from(call.arguments as Map);
            savedProfiles.removeWhere((p) => p['packageName'] == prof['packageName']);
            savedProfiles.add(prof);
            return true;
          case 'deleteAppProfile':
            final args = Map<dynamic, dynamic>.from(call.arguments as Map);
            savedProfiles.removeWhere((p) => p['packageName'] == args['packageName']);
            return true;
          case 'getReliabilitySnapshot':
            return {
              'components': [
                {
                  'id': 'floating_assistant',
                  'title': 'Floating Assistant',
                  'status': a11yRunning ? 'working' : 'needs_attention',
                  'requiredPermission': 'Accessibility Service',
                  'lastSuccessMs': 1700000000000,
                  'lastFailure': a11yRunning ? '' : 'Service disconnected',
                  'lastFailureMs': 0,
                  'guidance': a11yRunning ? 'Verified live.' : 'Re-enable Accessibility Service.',
                  'settingsAction': 'accessibility',
                  'canTest': true,
                  'description': 'Floating console overlay.',
                },
                {
                  'id': 'battery_restrictions',
                  'title': 'Battery & Background',
                  'status': 'not_supported',
                  'requiredPermission': 'Ignore Battery Optimizations',
                  'lastSuccessMs': 0,
                  'lastFailure': '',
                  'lastFailureMs': 0,
                  'guidance': 'Not exposed on this API level.',
                  'settingsAction': 'battery',
                  'canTest': false,
                  'description': 'Battery optimization status.',
                },
              ],
              'scheduler': {
                'wallpaperEnabled': false,
                'wallpaperNextScheduledMs': 0,
                'wallpaperPreviousRunMs': 0,
                'wallpaperLastResult': 'disabled',
                'wallpaperFailureReason': '',
                'blockerSchedulesEnabledCount': 1,
                'blockerSchedulesTotalCount': 1,
                'blockerPermissionsReady': a11yRunning,
                'lastBootRecoveryMs': 0,
              },
              'recentErrors': <Map<String, dynamic>>[],
              'device': {
                'manufacturer': 'Samsung',
                'brand': 'samsung',
                'model': 'Galaxy S24',
                'androidVersion': '15',
                'sdkInt': 35,
              },
            };
          case 'runDiagnosticProbe':
            return {'ok': true, 'detail': 'Self-check verified cleanly'};
          case 'generateDiagnosticReport':
            return jsonEncode({
              'app': 'Knurlo',
              'version': '1.0.0',
              'privacyGuarantee': 'Sanitized report with zero personal identifiers or screen text',
              'componentsCount': 2,
            });
          case 'clearDiagnosticLogs':
            return true;
          default:
            return true;
        }
      },
    );
  });

  Widget wrapStudio(Widget child) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: child,
    );
  }

  group('Action History & Compare-and-Restore', () {
    test('CompareAndRestoreEvaluator preserves manual user changes cleanly', () {
      const ringerItem = SettingSnapshotItem(
        key: 'ringerMode',
        label: 'Ringer Mode',
        originalValue: 2,
        appliedValue: 1,
      );
      expect(
        CompareAndRestoreEvaluator.evaluateItem(item: ringerItem, currentValue: 1),
        'restore',
      );
      expect(
        CompareAndRestoreEvaluator.evaluateItem(item: ringerItem, currentValue: 0),
        'skip_manual',
      );

      const unsupported = SettingSnapshotItem(
        key: 'pay',
        label: 'Pay',
        originalValue: null,
        appliedValue: true,
        canVerify: false,
      );
      expect(
        CompareAndRestoreEvaluator.evaluateItem(item: unsupported, currentValue: true),
        'unsupported',
      );
    });

    test('SmartMode activate -> manual edit -> deactivate restores only untouched keys', () async {
      // Initial baseline: ringer = 2 (Normal), keepAwake = false, shorts = off, blocker = false
      final result = await SmartModeController.activateMode(SmartModeId.study);
      expect(result.applied, isNotEmpty);
      expect(deviceState['keepAwake'], isTrue);
      expect(deviceState['ringerMode'], 1); // Vibrate set by Study
      expect(deviceState['shortsMode'], 'block');

      // User manually switches ringerMode to 0 (Silent) while Study Mode is active!
      deviceState['ringerMode'] = 0;

      // Deactivate Study Mode: keepAwake & shorts & blocker revert, manual ringerMode=0 is preserved!
      final report = await SmartModeController.deactivateActiveMode();
      expect(report, isNotNull);
      expect(deviceState['keepAwake'], isFalse);
      expect(deviceState['shortsMode'], 'off');
      expect(deviceState['ringerMode'], 0); // Preserved!
      expect(report!.skippedManual.any((s) => s.contains('Ringer')), isTrue);

      // Duplicate restore should be guarded cleanly.
      final snap = await ActionHistoryService.getLatestPendingModeSnapshot('study');
      expect(snap, isNull);
    });

    test('Action history logs persist and respect compare-and-restore duplicate guard', () async {
      final snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'smart_mode',
        label: 'Test Mode',
        items: const [
          SettingSnapshotItem(
            key: 'keepAwake',
            label: 'Keep Screen Awake',
            originalValue: false,
            appliedValue: true,
          ),
        ],
        activeModeName: 'work',
      );
      deviceState['keepAwake'] = true;

      await ActionHistoryService.recordEvent(
        actionName: 'Activated Test Mode',
        category: HistoryCategory.mode,
        triggerSource: TriggerSource.smartMode,
        reversible: true,
        undoSnapshotId: snapId,
      );

      final history = await ActionHistoryService.getHistory();
      expect(history.length, 1);
      expect(history.first.actionName, 'Activated Test Mode');

      final firstRestore = await ActionHistoryService.restoreSnapshotById(snapId);
      expect(firstRestore.alreadyRestored, isFalse);
      expect(deviceState['keepAwake'], isFalse);

      final secondRestore = await ActionHistoryService.restoreSnapshotById(snapId);
      expect(secondRestore.alreadyRestored, isTrue);
    });

    test('Interrupted restore recovery guard completes cleanly and clears lock', () async {
      final snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'smart_mode',
        label: 'Sleep Mode',
        items: const [
          SettingSnapshotItem(
            key: 'extraDimEnabled',
            label: 'Extra Dim',
            originalValue: false,
            appliedValue: true,
          ),
        ],
        activeModeName: 'sleep',
      );
      deviceState['extraDimEnabled'] = true;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('modemint_restore_in_progress', snapId);

      await ActionHistoryService.recoverInterruptedRestoreIfAny();
      expect(deviceState['extraDimEnabled'], isFalse);
      expect(prefs.getString('modemint_restore_in_progress'), isNull);
    });

    test('Emergency Stop Routines pauses unlocked blocker but keeps Strict Focus Lock active', () async {
      deviceState['appBlockerEnabled'] = true;
      deviceState['keepAwake'] = true;
      strictLockActive = true;

      final res = await SmartModeController.stopAllActiveRoutines();
      expect(deviceState['keepAwake'], isFalse);
      expect(deviceState['appBlockerEnabled'], isTrue); // Protected by Strict Focus Lock!
      expect(res.lockedNotices.isNotEmpty, isTrue);

      // When Strict Lock is OFF, Emergency Stop pauses App Blocker cleanly.
      strictLockActive = false;
      final res2 = await SmartModeController.stopAllActiveRoutines();
      expect(deviceState['appBlockerEnabled'], isFalse);
      expect(res2.lockedNotices, isEmpty);
    });
  });

  group('Context-Aware Console UI', () {
    testWidgets('Lists apps, supports search, opens editor, loads preset & saves profile',
        (WidgetTester tester) async {
      await tester.pumpWidget(wrapStudio(const AppProfilesScreen()));
      await tester.pumpAndSettle();

      expect(find.text('App Profiles'), findsOneWidget);
      expect(find.text('Default Console Layout'), findsOneWidget);
      expect(find.text('YouTube'), findsOneWidget);
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('PhonePe'), findsOneWidget);
      expect(find.text('PAY SHIELD'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Maps');
      await tester.pumpAndSettle();
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('YouTube'), findsNothing);

      await tester.tap(find.text('Google Maps'));
      await tester.pumpAndSettle();

      // Preset selection -> Navigation -> Save
      await tester.tap(find.text('Navigation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save App Profile'));
      await tester.pumpAndSettle();

      expect(calledMethods.contains('saveAppProfile'), isTrue);
      final savedMaps = savedProfiles.firstWhere((p) => p['packageName'] == 'com.google.android.apps.maps');
      expect(savedMaps['preset'], 'navigation');
      expect(savedMaps['autoKeepAwake'], isTrue);

      final history = await ActionHistoryService.getHistory();
      expect(history.any((e) => e.actionName == 'Saved Google Maps Profile' && e.reversible), isTrue);
    });
  });

  group('Device Reliability & Self-Check UI', () {
    testWidgets('Displays live verified states, triggers test probe, OEM guide & sanitized JSON preview',
        (WidgetTester tester) async {
      a11yRunning = false;

      await tester.pumpWidget(wrapStudio(const DiagnosticsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Device Reliability'), findsOneWidget);
      expect(find.text('ATTENTION'), findsOneWidget);
      expect(find.text('UNSUPPORTED'), findsOneWidget);

      await tester.tap(find.text('Test Now'));
      await tester.pumpAndSettle();
      expect(calledMethods.contains('runDiagnosticProbe'), isTrue);

      await tester.scrollUntilVisible(
        find.text('Diagnostic Report'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Diagnostic Report'));
      await tester.pumpAndSettle();

      expect(calledMethods.contains('generateDiagnosticReport'), isTrue);
      expect(find.text('Sanitized Diagnostic Report'), findsOneWidget);
      expect(find.textContaining('privacyGuarantee'), findsOneWidget);
    });
  });

  group('Action History Screen UI', () {
    testWidgets('Renders events, runs Undo Safely dialog, and shows Emergency Stop',
        (WidgetTester tester) async {
      final snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'smart_mode',
        label: 'Work Mode',
        items: const [
          SettingSnapshotItem(
            key: 'keepAwake',
            label: 'Keep Screen Awake',
            originalValue: false,
            appliedValue: true,
          ),
        ],
        activeModeName: 'work',
      );
      deviceState['keepAwake'] = true;

      await ActionHistoryService.recordEvent(
        actionName: 'Activated Work Mode',
        category: HistoryCategory.mode,
        triggerSource: TriggerSource.smartMode,
        relatedRule: 'Work Mode',
        reversible: true,
        undoSnapshotId: snapId,
      );

      await tester.pumpWidget(wrapStudio(const ActionHistoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Action History'), findsOneWidget);
      expect(find.text('Activated Work Mode'), findsOneWidget);
      expect(find.text('Undo Safely'), findsOneWidget);

      await tester.tap(find.text('Undo Safely'));
      await tester.pumpAndSettle();
      expect(find.text('Compare & Restore Summary'), findsOneWidget);
      expect(deviceState['keepAwake'], isFalse);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Restored'), findsWidgets);
    });
  });

  group('Splash Screen, Header & Studio Bottom Dock', () {
    testWidgets('KnurloSplashScreen animates justified logo/tagline and completes',
        (WidgetTester tester) async {
      bool done = false;
      await tester.pumpWidget(
        wrapStudio(
          KnurloSplashScreen(onFinished: () => done = true),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1150));
      expect(find.text('Knurlo'), findsOneWidget);
      expect(find.text('ARMED'), findsOneWidget);
      expect(find.text('POCKET'), findsOneWidget);
      expect(find.text('UTILITY'), findsOneWidget);
      expect(find.text('STUDIO'), findsOneWidget);
      expect(find.text('KEYS'), findsOneWidget);
      expect(find.text('PROFILES'), findsOneWidget);
      expect(done, isFalse);

      await tester.pump(const Duration(milliseconds: 800));
      expect(done, isTrue);
    });

    testWidgets('StudioBottomDock renders without 01-04 index digits and animates selection',
        (WidgetTester tester) async {
      int selected = 0;
      await tester.pumpWidget(
        wrapStudio(
          StatefulBuilder(
            builder: (context, setState) => Scaffold(
              bottomNavigationBar: StudioBottomDock(
                selectedIndex: selected,
                onSelected: (i) => setState(() => selected = i),
                items: const [
                  (
                    label: 'Home',
                    icon: Icons.grid_goldenratio_outlined,
                    activeIcon: Icons.grid_goldenratio_rounded,
                    activeColor: Color(0xFFFF5500),
                  ),
                  (
                    label: 'Control',
                    icon: Icons.tune_outlined,
                    activeIcon: Icons.tune_rounded,
                    activeColor: Color(0xFFFF5500),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('01'), findsNothing);
      expect(find.text('02'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Control'), findsOneWidget);

      await tester.tap(find.text('Control'));
      await tester.pumpAndSettle();
      expect(selected, 1);
    });
  });
}
