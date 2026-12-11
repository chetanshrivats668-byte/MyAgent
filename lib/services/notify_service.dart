import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

/// Local notifications: job results, reminders, and bot-task completions
/// that finish while the app is backgrounded.
class NotifyService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (_) {}
  }

  /// Android 13+ needs a runtime grant. Safe to call repeatedly.
  static Future<void> ensurePermission() async {
    try {
      final s = await Permission.notification.status;
      if (!s.isGranted) await Permission.notification.request();
    } catch (_) {}
  }

  static Future<void> show(String title, String body) async {
    try {
      await init();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'mybot_jobs',
          'Automations',
          importance: Importance.defaultImportance,
        ),
      );
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {}
  }
}
