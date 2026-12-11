import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'config/app_config.dart';
import 'config/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'services/app_state.dart';
import 'services/bg.dart';
import 'services/job_service.dart';
import 'services/notify_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await StorageService.init();
  } catch (e) {
    debugPrint('Hive init failed: $e');
  }
  try {
    await NotifyService.init();
    await NotifyService.ensurePermission();
  } catch (_) {}
  try {
    await BgService.init();
  } catch (_) {}
  AppState.watch();
  // Catch up on jobs missed while the app was closed.
  try {
    await JobService.runDue();
  } catch (_) {}
  runApp(const MybotApp());
}

class MybotApp extends StatefulWidget {
  const MybotApp({super.key});

  @override
  State<MybotApp> createState() => _MybotAppState();
}

class _MybotAppState extends State<MybotApp> {
  late bool _unlocked;
  late String _themeMode;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _unlocked = StorageService.isUnlocked();
    _themeMode = StorageService.setting('themeMode', 'light');
  }

  void _refreshTheme() {
    setState(() {
      _themeMode = StorageService.setting('themeMode', 'light');
    });
  }

  ThemeMode get _mode {
    switch (_themeMode) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.light;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Hive.box(AppConfig.settingsBox).listenable(),
      builder: (context, box, child) {
        _themeMode = StorageService.setting('themeMode', _themeMode);
        return MaterialApp(
          title: 'Mybot',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: _mode,
          home: _showSplash
              ? SplashScreen(
                  onComplete: () {
                    if (mounted) setState(() => _showSplash = false);
                  },
                )
              : (_unlocked
                    ? HomeScreen(
                        onSignOut: () => setState(() => _unlocked = false),
                        onThemeToggle: () async {
                          final next = _themeMode == 'light' ? 'dark' : 'light';
                          await StorageService.setSetting('themeMode', next);
                          setState(() => _themeMode = next);
                        },
                      )
                    : LoginScreen(
                        onUnlocked: () {
                          _refreshTheme();
                          setState(() => _unlocked = true);
                        },
                      )),
        );
      },
    );
  }
}
