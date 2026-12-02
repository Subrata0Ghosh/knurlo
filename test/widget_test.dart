import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:button_assistant/config/app_branding.dart';
import 'package:button_assistant/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calledMethods = <String>[];
  bool mockAccessibility = true;
  bool mockOverlay = true;
  bool mockDnd = true;
  bool mockStrictLockActive = false;
  bool mockQuickNotifEnabled = true;

  setUp(() {
    calledMethods.clear();
    mockAccessibility = true;
    mockOverlay = true;
    mockDnd = true;
    mockStrictLockActive = false;
    mockQuickNotifEnabled = true;

    SharedPreferences.setMockInitialValues({
      'modemint_onboarding_done': true,
      'service_enabled': false,
      'pill_position': 'nav_right',
      'pill_size': 'medium',
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.minimal.buttonassistant/channel'),
      (MethodCall methodCall) async {
        calledMethods.add(methodCall.method);
        switch (methodCall.method) {
          case 'checkPermissions':
            return {
              'accessibility': mockAccessibility,
              'accessibilityRunning': mockAccessibility,
              'overlay': mockOverlay,
              'notification': true,
              'usageStats': true,
              'batteryOptimization': true,
              'dndAccess': mockDnd,
              'serviceRunning': false,
              'notificationEnabled': mockQuickNotifEnabled,
              'paymentPaused': false,
              'strictLockActive': mockStrictLockActive,
              'deviceAdminActive': false,
            };
          case 'getOverlayNativePosition':
            return {
              'pillPosition': 'nav_right',
              'navBottomMarginDp': 10,
              'edgeYPercent': 0.36,
            };
          case 'getPaymentShieldConfig':
            return {
              'autoHideOverlay': true,
              'autoPauseAccessibility': false,
              'customPackages': <String>[],
              'isManualPaused': false,
              'pausedRemainingSeconds': 0,
            };
          case 'getShortsConfig':
            return {
              'mode': 'limit',
              'dailyLimit': 10,
              'countToday': 2,
              'youtubeShorts': true,
              'instagramReels': true,
              'facebookReels': true,
              'snapchatSpotlight': false,
              'dedicatedShortApps': true,
              'customShortApps': <String>[],
            };
          case 'getAppBlockerConfig':
            return {
              'enabled': true,
              'strictNow': false,
              'blockedPackages': <String>['com.instagram.android'],
              'schedules': [
                {
                  'id': 's1',
                  'name': 'Focus Hours',
                  'startMinutes': 540,
                  'endMinutes': 1020,
                  'days': [1, 2, 3, 4, 5],
                  'enabled': true,
                }
              ],
            };
          case 'getWebsiteBlockerConfig':
            return {
              'enabled': true,
              'followSchedule': false,
              'blockedWebsites': <String>['instagram.com'],
            };
          case 'saveWebsiteBlockerConfig':
            final args = Map<dynamic, dynamic>.from(methodCall.arguments as Map);
            return List<String>.from(args['blockedWebsites'] as List);
          case 'getInstalledApps':
            return [
              {
                'packageName': 'com.instagram.android',
                'appName': 'Instagram',
                'isSocial': true,
                'isPayment': false,
                'icon': '',
              },
            ];
          case 'getWallpaperConfig':
            return {
              'enabled': true,
              'mode': 'shuffle',
              'source': 'folder',
              'target': 'both',
              'intervalMinutes': 60,
              'shuffleRandom': true,
              'galleryUris': <String>[],
              'folderUri': 'content://tree/primary',
              'folderName': 'Walls',
              'folderImageCount': 12,
              'dayUris': <String, String>{},
            };
          case 'getChargingAlertConfig':
            return {'enabled': false, 'targetLevel': 90};
          case 'getControlPadConfig':
            return {
              'showLock': true,
              'showPower': true,
              'showVolume': true,
              'showScreenshot': true,
              'showPaySafe': true,
              'showHide': true,
            };
          case 'getVolumeInfo':
            return {'current': 8, 'max': 15, 'isMuted': false};
          case 'getRingerMode':
            return 2;
          case 'getBatteryInfo':
            return {
              'level': 92,
              'isCharging': true,
              'temperature': 27.5,
              'voltageMv': 4200,
              'pluggedType': 'AC Fast',
              'health': 'Good',
            };
          case 'getTodayUsageStats':
            return [
              {'packageName': 'com.android.chrome', 'appName': 'Chrome', 'minutes': 45},
            ];
          case 'getWeeklyUsageStats':
            return [
              {'dayShort': 'Mon', 'minutes': 90, 'isToday': false},
              {'dayShort': 'Tue', 'minutes': 60, 'isToday': true},
            ];
          case 'getDeviceUnlockCount':
            return 24;
          case 'getSystemDiagnostics':
            return {
              'ramTotalMb': 4000,
              'ramAvailMb': 1600,
              'ramUsedMb': 2400,
              'ramPercent': 60,
              'storageTotalGb': '16.0',
              'storageFreeGb': '4.5',
              'storageUsedGb': '11.5',
              'storagePercent': 72,
              'refreshRate': 120,
              'screenWidth': 1080,
              'screenHeight': 2400,
              'densityDpi': 420,
              'model': 'Pixel',
              'brand': 'Google',
              'androidVersion': '15',
              'sdkInt': 35,
              'uptime': '5h 12m',
            };
          case 'getMultiStreamVolumes':
            return {
              'media': {'current': 8, 'max': 15, 'isMuted': false},
              'ring': {'current': 5, 'max': 7, 'isMuted': false},
              'alarm': {'current': 6, 'max': 7, 'isMuted': false},
              'notification': {'current': 4, 'max': 7, 'isMuted': false},
            };
          case 'getExtraDimSettings':
            return {'enabled': false, 'opacity': 0.35};
          case 'getShakeAction':
            return 'none';
          case 'toggleTorch':
            return {'success': true, 'isOn': true};
          case 'getStrictLockConfig':
            return {
              'isActive': mockStrictLockActive,
              'untilMs': mockStrictLockActive ? 9999999999999 : 0,
              'remainingSeconds': mockStrictLockActive ? 3600 : 0,
              'blockUninstall': true,
              'deviceAdminActive': false,
            };
          case 'activateStrictLock':
            mockStrictLockActive = true;
            return {
              'isActive': true,
              'untilMs': 9999999999999,
              'remainingSeconds': 3600,
              'blockUninstall': true,
              'deviceAdminActive': false,
            };
          case 'isDeviceAdminActive':
            return false;
          case 'requestDeviceAdmin':
            return true;
          case 'removeDeviceAdmin':
            return !mockStrictLockActive;
          case 'getQuickNotificationEnabled':
            return mockQuickNotifEnabled;
          case 'setQuickNotificationEnabled':
            final args = Map<dynamic, dynamic>.from(methodCall.arguments as Map);
            mockQuickNotifEnabled = args['enable'] == true;
            return true;
          case 'getAppProfilesConfig':
            return {
              'enabled': true,
              'defaultProfile': {
                'packageName': '__default__',
                'appName': 'Default Console',
                'preset': 'default',
                'visibilityMode': 'show',
                'actions': <Map<String, dynamic>>[],
                'pillSize': 'inherit',
                'activeOpacity': -1.0,
                'autoKeepAwake': false,
                'autoExtraDim': false,
                'extraDimOpacity': 0.35,
              },
              'profiles': <Map<String, dynamic>>[],
              'activeForegroundPkg': '',
              'activeProfileSource': 'default',
            };
          case 'getKeepScreenOnState':
          case 'isTorchOn':
            return false;
          case 'getAppIcons':
            return <String, String>{};
          default:
            return true;
        }
      },
    );
  });

  testWidgets('Knurlo renders Home, Control, Focus, Tools, Settings and preserves actions',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pumpAndSettle();

    // Verify default Daylight Studio theme (ThemeMode.light)
    final initialMatApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(initialMatApp.themeMode, ThemeMode.light);

    // Home Studio Broadsheet header & Smart Modes
    expect(find.text(AppBranding.appName), findsOneWidget);
    expect(find.text(AppBranding.tagline), findsOneWidget);
    expect(find.text('SMART MODES'), findsOneWidget);
    expect(find.text('Study'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('VIRTUAL HARDWARE KEYS'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('VIRTUAL HARDWARE KEYS'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('QUICK ACTIONS'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('QUICK ACTIONS'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Lock'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Lock'));
    await tester.pump();

    // Quick action triggers original native method
    await tester.tap(find.text('Lock'));
    await tester.pump();
    expect(calledMethods.contains('lockScreen'), isTrue);

    await tester.scrollUntilVisible(
      find.text('${AppBranding.appName.toUpperCase()} SUITE'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('${AppBranding.appName.toUpperCase()} SUITE'), findsOneWidget);
    expect(find.text('Payment Shield'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Auto Wallpaper'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Auto Wallpaper'), findsOneWidget);

    // 4 Studio Dock destinations
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Control'), findsOneWidget);
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);

    // Control destination
    await tester.tap(find.text('Control'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Control Console'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('VIRTUAL HARDWARE KEYS'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('VIRTUAL HARDWARE KEYS'), findsWidgets);
    await tester.drag(find.byType(ListView).last, const Offset(0, -450));
    await tester.pump();
    expect(find.text('Nav Right'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Quick Notification Bar'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Quick Notification Bar'));
    await tester.pump();
    expect(find.text('Quick Notification Bar'), findsOneWidget);
    await tester.tap(find.text('Quick Notification Bar'));
    await tester.pump();
    expect(calledMethods.contains('setQuickNotificationEnabled'), isTrue);
    expect(mockQuickNotifEnabled, isFalse);

    // Focus destination (Timer -> Blocking -> Wellbeing)
    await tester.tap(find.text('Focus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Focus Progress'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Start Focus'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Short Break'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Short Break'), findsOneWidget);

    final verticalScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    await tester.tap(find.text('Blocking'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Strict Focus Lock & Uninstall Guard'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Activate Strict Lock (1h)'),
      120,
      scrollable: verticalScrollable.last,
    );
    await tester.tap(find.text('Activate Strict Lock (1h)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Lock for 1h'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(calledMethods.contains('activateStrictLock'), isTrue);
    expect(find.text('Strict Focus Lock Active'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Short-Video & Reels Guard'),
      180,
      scrollable: verticalScrollable.last,
    );
    expect(find.text('Short-Video & Reels Guard'), findsOneWidget);
    expect(find.text('YouTube Shorts'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Website Blocker'),
      250,
      scrollable: verticalScrollable.last,
    );
    expect(find.text('Website Blocker'), findsOneWidget);
    expect(find.text('Blocked Websites (1)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'https://www.reddit.com/r/all/');
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(calledMethods.contains('saveWebsiteBlockerConfig'), isTrue);
    expect(find.text('Blocked Websites (2)'), findsOneWidget);

    await tester.tap(find.text('Wellbeing'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.drag(find.byType(ListView).last, const Offset(0, -200));
    await tester.pump();
    expect(find.text('WEEKLY USAGE INSIGHTS'), findsOneWidget);

    // Tools destination + live inline directory filter
    await tester.tap(find.text('Tools'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tools'), findsWidgets);
    expect(find.text('BATTERY & POWER'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Auto Wallpaper Engine'),
      250,
      scrollable: verticalScrollable.last,
    );
    expect(find.text('Auto Wallpaper Engine'), findsOneWidget);
    expect(find.text('Active • Folder shuffle (12 images)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(TextField),
      -250,
      scrollable: verticalScrollable.last,
    );
    await tester.enterText(find.byType(TextField), 'wallpaper');
    await tester.pump();
    expect(find.text('BATTERY & POWER'), findsNothing);
    expect(find.text('Auto Wallpaper Engine'), findsOneWidget);

    // Settings & Theme switcher (Light -> Dark -> Light)
    await tester.tap(find.byTooltip('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final darkMatApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(darkMatApp.themeMode, ThemeMode.dark);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    final lightMatApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(lightMatApp.themeMode, ThemeMode.light);
  });

  testWidgets('Permission Centre handles denied permissions and shows Accessibility disclosure',
      (WidgetTester tester) async {
    mockAccessibility = false;
    mockOverlay = false;

    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Permission Centre'));
    await tester.pumpAndSettle();

    expect(find.text('Permission Centre'), findsOneWidget);
    expect(find.text('AccessibilityService Disclosure'), findsOneWidget);
    expect(find.text('Consent Needed'), findsOneWidget);

    await tester.tap(find.text('Review Consent & Enable Accessibility'));
    await tester.pumpAndSettle();
    expect(find.text('Accessibility Service Disclosure'), findsOneWidget);
    expect(find.text('I Agree & Open Settings'), findsOneWidget);
  });

  testWidgets('Setup Suite onboarding renders on first launch and completes to HomeScreen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'modemint_onboarding_done': false,
      'service_enabled': false,
    });
    mockAccessibility = false;
    mockOverlay = false;

    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pumpAndSettle();

    expect(find.text('Setup Suite'), findsOneWidget);
    expect(find.text('Accessibility Service'), findsOneWidget);
    expect(find.text('Display Over Apps (Overlays)'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text(AppBranding.appName), findsOneWidget);
    expect(find.text(AppBranding.tagline), findsOneWidget);
  });
}
