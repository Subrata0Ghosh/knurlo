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
        if (methodCall.method == 'checkPermissions') {
          return {
            'accessibility': true,
            'overlay': true,
            'notification': true,
            'usageStats': true,
            'batteryOptimization': true,
            'serviceRunning': false,
          };
        }
        if (methodCall.method == 'getVolumeInfo') {
          return {
            'current': 8,
            'max': 15,
            'isMuted': false,
          };
        }
        if (methodCall.method == 'getRingerMode') {
          return 2;
        }
        if (methodCall.method == 'getBatteryInfo') {
          return {
            'level': 95,
            'isCharging': false,
            'temperature': 26.5,
          };
        }
        if (methodCall.method == 'getTodayUsageStats') {
          return [
            {'packageName': 'com.android.chrome', 'appName': 'Chrome', 'minutes': 45},
            {'packageName': 'com.google.android.youtube', 'appName': 'YouTube', 'minutes': 30},
          ];
        }
        if (methodCall.method == 'getDeviceUnlockCount') {
          return 24;
        }
        if (methodCall.method == 'getSystemDiagnostics') {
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
            'model': 'Android SDK built for x86',
            'brand': 'Google',
            'androidVersion': '16',
            'sdkInt': 36,
            'uptime': '5h 12m',
          };
        }
        if (methodCall.method == 'getMultiStreamVolumes') {
          return {
            'media': {'current': 8, 'max': 15, 'isMuted': false},
            'ring': {'current': 5, 'max': 7, 'isMuted': false},
            'alarm': {'current': 6, 'max': 7, 'isMuted': false},
            'notification': {'current': 4, 'max': 7, 'isMuted': false},
          };
        }
        if (methodCall.method == 'getExtraDimSettings') {
          return {'enabled': false, 'opacity': 0.35};
        }
        if (methodCall.method == 'getShakeAction') {
          return 'none';
        }
        return true;
      },
    );
  });

  testWidgets('App renders Home Screen with Tabs, Controls and Tools', (WidgetTester tester) async {
    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Button Assistant'), findsWidgets);
    expect(find.text('Floating Assistant'), findsOneWidget);
    expect(find.text('Essential Android Tools'), findsOneWidget);
    expect(find.text('Virtual Power Button'), findsOneWidget);
    expect(find.text('Media Volume: 8 / 15'), findsOneWidget);
    expect(find.text('Regain Focus'), findsOneWidget);
    expect(find.text('Screen Time'), findsOneWidget);
    expect(find.text('Tools & Diag'), findsOneWidget);
  });
}
