import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:button_assistant/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.minimal.buttonassistant/channel'),
      (MethodCall methodCall) async {
        switch (methodCall.method) {
          case 'checkPermissions':
            return {
              'accessibility': true,
              'accessibilityRunning': true,
              'overlay': true,
              'notification': true,
              'usageStats': true,
              'batteryOptimization': true,
              'dndAccess': true,
              'serviceRunning': false,
              'paymentPaused': false,
            };
          case 'getOverlayNativePosition':
            return {
              'pillPosition': 'right_edge',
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
          case 'getWallpaperConfig':
            return {
              'enabled': false,
              'mode': 'shuffle',
              'source': 'gallery',
              'target': 'both',
              'intervalMinutes': 60,
              'shuffleRandom': true,
              'galleryUris': <String>[],
              'folderUri': '',
              'folderName': '',
              'folderImageCount': 0,
              'dayUris': <String, String>{},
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
          case 'getInstalledApps':
            return [
              {
                'packageName': 'com.instagram.android',
                'appName': 'Instagram',
                'isSocial': true,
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
          case 'getVolumeInfo':
            return {'current': 8, 'max': 15, 'isMuted': false};
          case 'getRingerMode':
            return 2;
          case 'getBatteryInfo':
            return {'level': 95, 'isCharging': false, 'temperature': 26.5};
          case 'getTodayUsageStats':
            return [
              {'packageName': 'com.android.chrome', 'appName': 'Chrome', 'minutes': 45},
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
              'refreshRate': 60,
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
          default:
            return true;
        }
      },
    );
  });

  testWidgets('Redesigned app renders Assistant, Blocker, Focus, and Tools tabs', (WidgetTester tester) async {
    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Assistant tab
    expect(find.text('Button Assistant'), findsWidgets);
    expect(find.text('Floating Pill'), findsOneWidget);
    expect(find.text('PhonePe & Paytm Payment Shield'), findsOneWidget);
    expect(find.text('Position & Nav Bar Placement'), findsOneWidget);
    expect(find.text('Nav Left'), findsOneWidget);
    expect(find.text('Nav Right'), findsOneWidget);

    // Navigation bar tabs
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.text('Blocker'), findsOneWidget);
    expect(find.text('Wallpaper'), findsOneWidget);
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);

    // Switch to Blocker tab
    await tester.tap(find.text('Blocker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Short-Video & Reels Guard'), findsOneWidget);
    expect(find.text('Today: 2 / 10 Shorts'), findsOneWidget);
    expect(find.text('YouTube Shorts'), findsOneWidget);
    expect(find.text('Instagram Reels'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Scheduled App Blocker'), 200);
    expect(find.text('Scheduled App Blocker'), findsOneWidget);

    // Switch to Wallpaper tab
    await tester.tap(find.text('Wallpaper'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Auto Wallpaper'), findsOneWidget);
    expect(find.text('Auto Wallpaper Changer'), findsOneWidget);

    // Switch to Focus tab
    await tester.tap(find.text('Focus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Focus & Wellbeing'), findsOneWidget);

    // Switch to Tools tab
    await tester.tap(find.text('Tools'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Tools & Diagnostics'), findsOneWidget);
  });
}
