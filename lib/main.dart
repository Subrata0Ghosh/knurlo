import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/modemint_components.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ButtonAssistantApp());
}

class ButtonAssistantApp extends StatefulWidget {
  const ButtonAssistantApp({super.key});

  @override
  State<ButtonAssistantApp> createState() => _ButtonAssistantAppState();
}

class _ButtonAssistantAppState extends State<ButtonAssistantApp> {
  final ThemeController _themeController = ThemeController();
  bool? _onboardingDone;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    await _themeController.load();
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool(OnboardingScreen.prefKeyOnboardingDone) ?? false;
    if (mounted) {
      setState(() => _onboardingDone = done);
    }
  }

  @override
  void dispose() {
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeController,
      builder: (context, _) {
        final effectiveDark = _themeController.mode == ThemeMode.dark ||
            (_themeController.mode == ThemeMode.system &&
                MediaQuery.maybePlatformBrightnessOf(context) == Brightness.dark);

        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: effectiveDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: effectiveDark
                ? KnurloColors.dark.secondaryBackground
                : KnurloColors.light.secondaryBackground,
            systemNavigationBarIconBrightness: effectiveDark ? Brightness.light : Brightness.dark,
          ),
        );

        final homeWidget = _onboardingDone == null
            ? const Scaffold(
                body: Center(
                  child: KnurloLogo(size: 72),
                ),
              )
            : (_onboardingDone!
                ? HomeScreen(themeController: _themeController)
                : OnboardingScreen(
                    onCompleted: () {
                      if (mounted) setState(() => _onboardingDone = true);
                    },
                  ));

        return MaterialApp(
          title: AppTheme.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: _themeController.mode,
          home: homeWidget,
        );
      },
    );
  }
}
