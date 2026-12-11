import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/project.dart';

/// Projects: user-created folders (via "+" on homepage) holding saved
/// AI artifacts (images, ppt, excel, code, files). Long-press any AI
/// output to save it here.
class ProjectService {
  static const _boxName = 'projects_box';
  static const _uuid = Uuid();

  static Future<Box> _box() async {
    if (!Hive.isBoxOpen(_boxName)) await Hive.openBox(_boxName);
    return Hive.box(_boxName);
  }

  static Future<List<Project>> all() async {
    final b = await _box();
    final out = <Project>[];
    for (final v in b.values) {
      if (v is Map) {
        try {
          out.add(Project.fromMap(Map.from(v)));
        } catch (_) {}
      }
    }
    out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return out;
  }

  static Future<Project> create(String name, {String description = ''}) async {
    final p = Project(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Untitled project' : name.trim(),
      description: description.trim(),
    );
    await save(p);
    return p;
  }

  static Future<void> save(Project p) async {
    final b = await _box();
    p.updatedAt = DateTime.now();
    await b.put(p.id, p.toMap());
  }

  static Future<void> delete(String id) async {
    final b = await _box();
    await b.delete(id);
  }

  static Future<void> addArtifact(String projectId, ProjectArtifact a) async {
    final b = await _box();
    final v = b.get(projectId);
    if (v is! Map) return;
    final p = Project.fromMap(Map.from(v));
    p.artifacts.insert(0, a);
    p.updatedAt = DateTime.now();
    await b.put(p.id, p.toMap());
  }

  static Future<void> removeArtifact(
    String projectId,
    String artifactId,
  ) async {
    final b = await _box();
    final v = b.get(projectId);
    if (v is! Map) return;
    final p = Project.fromMap(Map.from(v));
    p.artifacts.removeWhere((a) => a.id == artifactId);
    p.updatedAt = DateTime.now();
    await b.put(p.id, p.toMap());
  }
}
