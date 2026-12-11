import 'package:hive_flutter/hive_flutter.dart';
import 'storage_service.dart';

/// Cross-conversation memory + custom instructions.
/// Stored locally in Hive; injected into every prompt as [memoryBlock].
class MemoryService {
  static const _boxName = 'memory_box';
  static const _factsKey = 'facts';

  static Future<Box> _box() async {
    if (!Hive.isBoxOpen(_boxName)) {
      await Hive.openBox(_boxName);
    }
    return Hive.box(_boxName);
  }

  static Future<List<String>> facts() async {
    try {
      final b = await _box();
      final v = b.get(_factsKey, defaultValue: <String>[]);
      if (v is List) return v.map((e) => e.toString()).toList();
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<void> remember(String fact) async {
    final f = fact.trim();
    if (f.isEmpty) return;
    final b = await _box();
    final cur = await facts();
    if (cur.any((e) => e.toLowerCase() == f.toLowerCase())) return;
    cur.add(f);
    await b.put(_factsKey, cur.take(200).toList());
  }

  static Future<void> forget(String fact) async {
    final b = await _box();
    final cur = await facts();
    cur.removeWhere((e) => e.toLowerCase().contains(fact.toLowerCase()));
    await b.put(_factsKey, cur);
  }

  static Future<void> clear() async {
    final b = await _box();
    await b.put(_factsKey, <String>[]);
  }

  static String customInstructions() =>
      StorageService.setting('customInstructions', '');

  static Future<void> setCustomInstructions(String v) =>
      StorageService.setSetting('customInstructions', v);

  /// Injected into system prompt. Empty when nothing stored.
  static Future<String> memoryBlock() async {
    final f = await facts();
    final ci = customInstructions();
    final buf = StringBuffer();
    if (ci.trim().isNotEmpty) {
      buf.writeln('[Custom instructions from user]: ${ci.trim()}');
    }
    if (f.isNotEmpty) {
      buf.writeln('[Long-term memory across conversations]:');
      for (final e in f.take(50)) {
        buf.writeln('- $e');
      }
    }
    return buf.toString();
  }
}
