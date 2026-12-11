import 'package:hive_flutter/hive_flutter.dart';
import '../config/app_config.dart';
import '../models/conversation.dart';
import '../models/project.dart';

class StorageService {
  static const String _projectsBox = 'projects_v2';
  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox(AppConfig.authBox);
    await Hive.openBox(AppConfig.chatBox);
    await Hive.openBox(AppConfig.settingsBox);
    await Hive.openBox(_projectsBox);
  }

  // Auth
  static bool isUnlocked() {
    try {
      return Hive.box(AppConfig.authBox).get(AppConfig.authKey) == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setUnlocked(bool v) async {
    await Hive.box(AppConfig.authBox).put(AppConfig.authKey, v);
  }

  // Settings (generic key-value)
  static T setting<T>(String key, T fallback) {
    try {
      return Hive.box(AppConfig.settingsBox).get(key, defaultValue: fallback)
          as T;
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> setSetting(String key, Object? value) =>
      Hive.box(AppConfig.settingsBox).put(key, value);

  // Conversations stored as Map keyed by id.
  static List<Conversation> loadConversations() {
    try {
      final box = Hive.box(AppConfig.chatBox);
      final list = <Conversation>[];
      for (final v in box.values) {
        if (v is Map) {
          try {
            list.add(Conversation.fromMap(Map.from(v)));
          } catch (_) {}
        }
      }
      list.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveConversation(Conversation c) =>
      Hive.box(AppConfig.chatBox).put(c.id, c.toMap());

  static Future<void> deleteConversation(String id) =>
      Hive.box(AppConfig.chatBox).delete(id);

  static Future<void> clearAll() => Hive.box(AppConfig.chatBox).clear();

  // ── Projects ─────────────────────────────────────────────────────────────────
  static List<Project> loadProjects() {
    try {
      final box = Hive.box(_projectsBox);
      final list = <Project>[];
      for (final v in box.values) {
        if (v is Map) {
          try {
            list.add(Project.fromMap(Map.from(v)));
          } catch (_) {}
        }
      }
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveProject(Project p) =>
      Hive.box(_projectsBox).put(p.id, p.toMap());

  static Future<void> deleteProject(String id) =>
      Hive.box(_projectsBox).delete(id);
}
