import 'package:hive_flutter/hive_flutter.dart';

/// Scheduled automations (in-app scheduler).
/// Stores one-shot/daily reminders in Hive; ChatScreen checks due items
/// on start and on resume, then fires them as assistant messages +
/// optional TTS. No background plugin needed for MVP.
class ReminderService {
  static const _boxName = 'reminders_box';

  static Future<Box> _box() async {
    if (!Hive.isBoxOpen(_boxName)) await Hive.openBox(_boxName);
    return Hive.box(_boxName);
  }

  static Future<String> schedule({
    required String text,
    required DateTime at,
  }) async {
    final b = await _box();
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    await b.put(id, {
      'id': id,
      'text': text,
      'at': at.toIso8601String(),
      'done': false,
    });
    return id;
  }

  static Future<List<Map<String, dynamic>>> all() async {
    final b = await _box();
    final out = <Map<String, dynamic>>[];
    for (final k in b.keys) {
      final v = b.get(k);
      if (v is Map) {
        out.add({
          'id': k.toString(),
          'text': (v['text'] ?? '').toString(),
          'at': (v['at'] ?? '').toString(),
          'done': v['done'] == true,
        });
      }
    }
    out.sort((a, b) => a['at'].toString().compareTo(b['at'].toString()));
    return out;
  }

  static Future<List<Map<String, dynamic>>> due() async {
    final items = await all();
    final now = DateTime.now();
    return items.where((e) {
      if (e['done'] == true) return false;
      final at = DateTime.tryParse(e['at'].toString());
      return at != null && !at.isAfter(now);
    }).toList();
  }

  static Future<void> markDone(String id) async {
    await toggleDone(id, true);
  }

  static Future<void> toggleDone(String id, bool done) async {
    final b = await _box();
    final v = b.get(id);
    if (v is Map) {
      await b.put(id, {...Map<String, dynamic>.from(v), 'done': done});
    }
  }

  static Future<void> delete(String id) async {
    final b = await _box();
    await b.delete(id);
  }

  static Future<void> clearCompleted() async {
    final b = await _box();
    final keysToDelete = <dynamic>[];
    for (final k in b.keys) {
      final v = b.get(k);
      if (v is Map && v['done'] == true) {
        keysToDelete.add(k);
      }
    }
    for (final k in keysToDelete) {
      await b.delete(k);
    }
  }

  /// Parses `/remind in 10m|2h|30s <text>` and `/remind at HH:MM <text>`.
  static DateTime? parseWhen(String input) {
    final t = input.trim().toLowerCase();
    var m = RegExp(r'in\s+(\d+)\s*(s|sec|m|min|h|hour|d|day)').firstMatch(t);
    if (m != null) {
      final n = int.tryParse(m.group(1)!) ?? 0;
      final unit = m.group(2)!;
      final secs = unit.startsWith('s')
          ? n
          : unit.startsWith('m')
          ? n * 60
          : unit.startsWith('h')
          ? n * 3600
          : n * 86400;
      return DateTime.now().add(Duration(seconds: secs));
    }
    m = RegExp(r'at\s+(\d{1,2}):(\d{2})').firstMatch(t);
    if (m != null) {
      final hh = int.tryParse(m.group(1)!) ?? 0;
      final mm = int.tryParse(m.group(2)!) ?? 0;
      final now = DateTime.now();
      var at = DateTime(now.year, now.month, now.day, hh, mm);
      if (at.isBefore(now)) at = at.add(const Duration(days: 1));
      return at;
    }
    return null;
  }
}
