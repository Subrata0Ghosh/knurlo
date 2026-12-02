import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'services/action_history_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ButtonAssistantApp());
}

class ButtonAssistantApp extends StatefulWidget {
  final bool enableSplash;

  const ButtonAssistantApp({super.key, this.enableSplash = true});

  @override
  State<ButtonAssistantApp> createState() => _ButtonAssistantAppState();
}

class _ButtonAssistantAppState extends State<ButtonAssistantApp> {
  final ThemeController _themeController = ThemeController();
  bool? _onboardingDone;
  late bool _splashDone;

  @override
  void initState() {
    super.initState();
    _splashDone = !widget.enableSplash;
    _initApp();
  }

  Future<void> _initApp() async {
    await _themeController.load();
    await ActionHistoryService.recoverInterruptedRestoreIfAny();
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

        final Widget activeHome;
        if (!_splashDone || _onboardingDone == null) {
          activeHome = KnurloSplashScreen(
            key: const ValueKey('splash'),
            onFinished: () {
              if (mounted) setState(() => _splashDone = true);
            },
          );
        } else if (!_onboardingDone!) {
          activeHome = OnboardingScreen(
            key: const ValueKey('onboarding'),
            onCompleted: () {
              if (mounted) setState(() => _onboardingDone = true);
            },
          );
        } else {
          activeHome = HomeScreen(
            key: const ValueKey('home'),
            themeController: _themeController,
          );
        }

        return MaterialApp(
          title: AppTheme.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: _themeController.mode,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final isSplash = child.key == const ValueKey('splash');
              if (isSplash) {
                return FadeTransition(opacity: animation, child: child);
              }
              final slide = Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(animation);
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: activeHome,
          ),
        );
      },
    );
  }
}
