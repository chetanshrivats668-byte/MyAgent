import 'package:hive_flutter/hive_flutter.dart';
import 'package:workmanager/workmanager.dart';
import 'job_service.dart';
import 'notify_service.dart';

/// Headless entrypoint: runs due automation jobs with the app closed.
/// Android: periodic every 15 min (OS minimum, Doze/battery-saver apply).
/// iOS: opportunistic background fetch (~30s, OS-decided).
/// Phone OFF cannot run here — that needs the server path (README).
@pragma('vm:entry-point')
void bgDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Hive.initFlutter();
      await Hive.openBox('settings_box');
      await NotifyService.init();
      final ran = await JobService.runDue();
      if (ran.isNotEmpty) {
        await NotifyService.show(
          'Mybot ran ${ran.length} automation${ran.length == 1 ? '' : 's'}',
          ran.first.length > 180
              ? '${ran.first.substring(0, 180)}…'
              : ran.first,
        );
      }
    } catch (_) {}
    return Future.value(true);
  });
}

class BgService {
  static const taskName = 'mybot-automations';

  static Future<void> init() async {
    try {
      await Workmanager().initialize(bgDispatcher);
      await Workmanager().registerPeriodicTask(
        taskName,
        taskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (_) {}
  }
}
