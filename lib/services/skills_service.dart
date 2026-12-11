import 'package:hive_flutter/hive_flutter.dart';

/// Reusable skills / prompt workflows.
/// User can save any prompt template as `/skillName` and reuse it.
class SkillsService {
  static const _boxName = 'skills_box';

  static Future<Box> _box() async {
    if (!Hive.isBoxOpen(_boxName)) await Hive.openBox(_boxName);
    return Hive.box(_boxName);
  }

  static Future<Map<String, String>> all() async {
    final b = await _box();
    final out = <String, String>{};
    for (final k in b.keys) {
      out[k.toString()] = (b.get(k) ?? '').toString();
    }
    return out;
  }

  static Future<void> save(String name, String prompt) async {
    final n = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '');
    if (n.isEmpty || prompt.trim().isEmpty) return;
    final b = await _box();
    await b.put(n, prompt.trim());
  }

  static Future<void> delete(String name) async {
    final b = await _box();
    await b.delete(name.trim().toLowerCase());
  }

  static Future<String?> get(String name) async {
    final b = await _box();
    final v = b.get(name.trim().toLowerCase());
    return v?.toString();
  }
}
