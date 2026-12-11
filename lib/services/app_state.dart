import 'package:flutter/widgets.dart';

/// Tracks whether the app is in the foreground so long bot tasks can
/// post a system notification on completion instead of staying silent.
class AppState with WidgetsBindingObserver {
  static bool isForeground = true;
  static final AppState _instance = AppState._();
  AppState._();

  static void watch() {
    try {
      WidgetsBinding.instance.removeObserver(_instance);
    } catch (_) {}
    try {
      WidgetsBinding.instance.addObserver(_instance);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    isForeground = state == AppLifecycleState.resumed;
  }
}
