import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import 'notify_service.dart';
import 'plugin_service.dart';
import 'reminder_service.dart';

/// Persistent automation jobs: plugin + args + schedule.
/// Runs in-app (foreground check), in the background isolate (Workmanager),
/// and — with your own server hitting the same plugin semantics — with the
/// phone off. See README "Autonomy" for the server sketch.
class AutomationJob {
  final String id;
  final String name;
  final String pluginId;
  final Map<String, String> args;
  final String schedule; // once | daily | interval
  final String at; // ISO time (once/daily) or minutes (interval)
  final bool enabled;
  final String lastStatus;
  final String lastRun;

  AutomationJob({
    required this.id,
    required this.name,
    required this.pluginId,
    required this.args,
    required this.schedule,
    required this.at,
    this.enabled = true,
    this.lastStatus = '',
    this.lastRun = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'pluginId': pluginId,
    'args': args,
    'schedule': schedule,
    'at': at,
    'enabled': enabled,
    'lastStatus': lastStatus,
    'lastRun': lastRun,
  };

  factory AutomationJob.fromMap(Map m) => AutomationJob(
    id: (m['id'] ?? '').toString(),
    name: (m['name'] ?? 'Job').toString(),
    pluginId: (m['pluginId'] ?? '').toString(),
    args: ((m['args'] as Map?) ?? {}).map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
    schedule: (m['schedule'] ?? 'once').toString(),
    at: (m['at'] ?? '').toString(),
    enabled: m['enabled'] != false,
    lastStatus: (m['lastStatus'] ?? '').toString(),
    lastRun: (m['lastRun'] ?? '').toString(),
  );

  AutomationJob copyWith({
    bool? enabled,
    String? lastStatus,
    String? lastRun,
    String? at,
  }) => AutomationJob(
    id: id,
    name: name,
    pluginId: pluginId,
    args: args,
    schedule: schedule,
    at: at ?? this.at,
    enabled: enabled ?? this.enabled,
    lastStatus: lastStatus ?? this.lastStatus,
    lastRun: lastRun ?? this.lastRun,
  );
}

class JobService {
  static const _boxName = 'jobs_box';
  static const _logBox = 'jobs_log_box';
  static const _uuid = Uuid();

  static Future<Box> _box() async {
    if (!Hive.isBoxOpen(_boxName)) await Hive.openBox(_boxName);
    return Hive.box(_boxName);
  }

  static Future<Box> _logs() async {
    if (!Hive.isBoxOpen(_logBox)) await Hive.openBox(_logBox);
    return Hive.box(_logBox);
  }

  static Future<List<AutomationJob>> all() async {
    final b = await _box();
    final out = <AutomationJob>[];
    for (final v in b.values) {
      if (v is Map) {
        try {
          out.add(AutomationJob.fromMap(Map<String, dynamic>.from(v)));
        } catch (_) {}
      }
    }
    return out;
  }

  static Future<AutomationJob> create({
    required String name,
    required String pluginId,
    required Map<String, String> args,
    required String schedule,
    required String at,
  }) async {
    final b = await _box();
    final job = AutomationJob(
      id: _uuid.v4(),
      name: name,
      pluginId: pluginId,
      args: args,
      schedule: schedule,
      at: at,
    );
    await b.put(job.id, job.toMap());
    return job;
  }

  static Future<void> save(AutomationJob job) async {
    final b = await _box();
    await b.put(job.id, job.toMap());
  }

  static Future<void> delete(String id) async {
    final b = await _box();
    await b.delete(id);
  }

  /// Parses "in 10m", "at 21:30", "daily 09:00", "every 30m".
  /// Returns (schedule, at) or null.
  static List<String>? parseSchedule(String input) {
    final t = input.trim().toLowerCase();
    var m = RegExp(r'^daily\s+(\d{1,2}):(\d{2})').firstMatch(t);
    if (m != null) {
      final now = DateTime.now();
      var at = DateTime(
        now.year,
        now.month,
        now.day,
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
      );
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      return ['daily', at.toIso8601String()];
    }
    m = RegExp(r'^every\s+(\d+)\s*(m|min|h|hour)').firstMatch(t);
    if (m != null) {
      final n = int.parse(m.group(1)!);
      final mins = m.group(2)!.startsWith('h') ? n * 60 : n;
      return ['interval', '$mins'];
    }
    final once = ReminderService.parseWhen(t);
    if (once != null) return ['once', once.toIso8601String()];
    return null;
  }

  static bool _isDue(AutomationJob job, DateTime now) {
    if (!job.enabled) return false;
    if (job.schedule == 'once') {
      if (job.lastRun.isNotEmpty) return false;
      final at = DateTime.tryParse(job.at);
      return at != null && !at.isAfter(now);
    }
    if (job.schedule == 'daily') {
      final at = DateTime.tryParse(job.at);
      if (at == null) return false;
      // Due when today's slot passed and last run was before today.
      final slot = DateTime(now.year, now.month, now.day, at.hour, at.minute);
      if (slot.isAfter(now)) return false;
      final last = DateTime.tryParse(job.lastRun);
      if (last == null) return true;
      final lastDay = DateTime(last.year, last.month, last.day);
      return lastDay.isBefore(DateTime(now.year, now.month, now.day));
    }
    if (job.schedule == 'interval') {
      final mins = int.tryParse(job.at) ?? 0;
      if (mins <= 0) return false;
      final last = DateTime.tryParse(job.lastRun);
      if (last == null) return true;
      return now.difference(last).inMinutes >= mins;
    }
    return false;
  }

  static Future<List<AutomationJob>> due() async {
    final now = DateTime.now();
    return (await all()).where((j) => _isDue(j, now)).toList();
  }

  /// Executes one job: plugin run → log → notification. Never throws.
  static Future<String> runOne(AutomationJob job) async {
    final plugin = PluginService.byId(job.pluginId);
    if (plugin == null) return 'unknown plugin ${job.pluginId}';
    PluginResult res;
    try {
      res = await plugin.run(job.args);
    } catch (e) {
      res = PluginResult(ok: false, message: '$e');
    }
    final status = res.ok ? 'ok' : 'fail';
    final line =
        '${DateTime.now().toIso8601String()} [${job.name}] $status: ${res.message}';
    try {
      final logs = await _logs();
      final cur = (logs.get('lines') as List? ?? [])
          .map((e) => e.toString())
          .toList();
      cur.insert(0, line);
      await logs.put('lines', cur.take(200).toList());
    } catch (_) {}
    await save(
      job.copyWith(
        lastStatus: '${res.ok ? '✅' : '❌'} ${res.message}',
        lastRun: DateTime.now().toIso8601String(),
        // Reschedule daily keeping the same time-of-day slot.
        at: job.schedule == 'daily' ? _nextDailySlot(job.at) : job.at,
      ),
    );
    try {
      await NotifyService.show(
        res.ok
            ? 'Automation done: ${job.name}'
            : 'Automation failed: ${job.name}',
        res.message.length > 180
            ? '${res.message.substring(0, 180)}…'
            : res.message,
      );
    } catch (_) {}
    return line;
  }

  static String _nextDailySlot(String atIso) {
    final at = DateTime.tryParse(atIso);
    final now = DateTime.now();
    final h = at?.hour ?? now.hour;
    final min = at?.minute ?? now.minute;
    return DateTime(
      now.year,
      now.month,
      now.day,
      h,
      min,
    ).add(const Duration(days: 1)).toIso8601String();
  }

  /// Runs every due job. Called from UI, background isolate, or server.
  static Future<List<String>> runDue() async {
    final out = <String>[];
    for (final job in await due()) {
      // Side-effect plugins still need their auto-consent, even scheduled.
      final plugin = PluginService.byId(job.pluginId);
      if (plugin != null && !PluginService.autoEnabled(plugin)) {
        await save(
          job.copyWith(
            lastStatus: '⏸️ waiting for auto-run consent (Plugins tab)',
            lastRun: job.lastRun,
          ),
        );
        continue;
      }
      out.add(await runOne(job));
    }
    return out;
  }

  static Future<List<String>> recentLogs() async {
    try {
      final logs = await _logs();
      return (logs.get('lines') as List? ?? [])
          .map((e) => e.toString())
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> clearLogs() async {
    try {
      final logs = await _logs();
      await logs.put('lines', <String>[]);
    } catch (_) {}
  }
}
