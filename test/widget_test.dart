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
        return true;
      },
    );
  });

  testWidgets('App renders Home Screen with controls after initialization', (WidgetTester tester) async {
    await tester.pumpWidget(const ButtonAssistantApp());
    await tester.pumpAndSettle();

    expect(find.text('Button Assistant'), findsWidgets);
    expect(find.text('Floating Assistant'), findsOneWidget);
    expect(find.text('Virtual Power Button'), findsOneWidget);
    expect(find.text('Media Volume: 8 / 15'), findsOneWidget);
  });
}
