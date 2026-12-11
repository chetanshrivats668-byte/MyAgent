import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// File generation + cross-device sync + context transfer.
/// Generates txt/md/csv/html files, shares via share_plus,
/// exports/imports full chat JSON for cross-device sync,
/// imports ChatGPT/Claude-style exports.
class ExportService {
  static Future<String> _write(String filename, String content) async {
    final dir = await getTemporaryDirectory();
    final safe = filename.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');
    final f = File('${dir.path}/$safe');
    await f.writeAsString(content);
    return f.path;
  }

  static Future<String?> shareTextFile(String filename, String content) async {
    try {
      final path = await _write(filename, content);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: filename),
      );
      return null;
    } catch (e) {
      return 'Share failed: $e';
    }
  }

  static Future<String?> shareBytes(String filename, Uint8List bytes) async {
    try {
      final dir = await getTemporaryDirectory();
      final safe = filename.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');
      final f = File('${dir.path}/$safe');
      await f.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(f.path)], text: filename),
      );
      return null;
    } catch (e) {
      return 'Share failed: $e';
    }
  }

  /// Save-only variants (for in-app preview + Share button).
  static Future<String> saveTextFile(String filename, String content) async {
    return _write(filename, content);
  }

  static Future<String> saveBytesFile(String filename, Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final safe = filename.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');
    final f = File('${dir.path}/$safe');
    await f.writeAsBytes(bytes);
    return f.path;
  }

  static Future<String?> sharePath(String path, {String? text}) async {
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(path)], text: text ?? path),
      );
      return null;
    } catch (e) {
      return 'Share failed: $e';
    }
  }

  static String toCsv(List<List<String>> rows) {
    String esc(String c) {
      if (c.contains(',') || c.contains('"') || c.contains('\n')) {
        return '"${c.replaceAll('"', '""')}"';
      }
      return c;
    }

    return rows.map((r) => r.map(esc).join(',')).join('\n');
  }

  /// Export all conversations as JSON (cross-device sync payload).
  static String exportJson(List<Map<String, dynamic>> convMaps) =>
      jsonEncode({'app': 'mybot', 'version': 1, 'conversations': convMaps});

  /// Parse our own export OR ChatGPT/Claude-style exports (best-effort).
  /// Returns normalized [{title, messages:[{role, content}]}].
  static List<Map<String, dynamic>> parseImport(String raw) {
    final out = <Map<String, dynamic>>[];
    dynamic data;
    try {
      data = jsonDecode(raw);
    } catch (_) {
      // Plain text fallback: single conversation.
      return [
        {
          'title': 'Imported notes',
          'messages': [
            {
              'role': 'user',
              'content': raw.length > 20000 ? raw.substring(0, 20000) : raw,
            },
          ],
        },
      ];
    }
    try {
      if (data is Map && data['conversations'] is List) {
        // Native mybot export.
        for (final c in (data['conversations'] as List)) {
          if (c is Map) {
            out.add({
              'title': (c['title'] ?? 'Imported').toString(),
              'personaId': (c['personaId'] ?? 'study').toString(),
              'messages': ((c['messages'] as List?) ?? [])
                  .whereType<Map>()
                  .map(
                    (m) => {
                      'role': (m['role'] ?? 'user').toString(),
                      'content': (m['content'] ?? '').toString(),
                    },
                  )
                  .toList(),
            });
          }
        }
        return out;
      }
      if (data is List) {
        // ChatGPT conversations.json style: [{title, mapping:{...}}]
        for (final c in data) {
          if (c is Map) {
            final title = (c['title'] ?? c['name'] ?? 'Imported').toString();
            final msgs = <Map<String, String>>[];
            if (c['mapping'] is Map) {
              final mapping = c['mapping'] as Map;
              final ordered = mapping.values.whereType<Map>().toList()
                ..sort((a, b) {
                  final ta = (a['message']?['create_time'] ?? 0);
                  final tb = (b['message']?['create_time'] ?? 0);
                  return (ta is num ? ta : 0).compareTo(tb is num ? tb : 0);
                });
              for (final n in ordered) {
                final m = n['message'];
                if (m is Map) {
                  final role = (m['author']?['role'] ?? m['role'] ?? '')
                      .toString();
                  final parts = m['content']?['parts'];
                  final text = parts is List
                      ? parts.map((e) => e.toString()).join('\n')
                      : (m['content']?.toString() ?? '');
                  if (text.trim().isEmpty) continue;
                  msgs.add({
                    'role': role == 'assistant' ? 'assistant' : 'user',
                    'content': text,
                  });
                }
              }
            } else if (c['messages'] is List) {
              for (final m in (c['messages'] as List)) {
                if (m is Map) {
                  msgs.add({
                    'role': (m['role'] ?? 'user').toString(),
                    'content': (m['content'] ?? m['text'] ?? '').toString(),
                  });
                }
              }
            }
            if (msgs.isNotEmpty) {
              out.add({'title': title, 'personaId': 'study', 'messages': msgs});
            }
          }
        }
      }
    } catch (_) {}
    return out;
  }
}
