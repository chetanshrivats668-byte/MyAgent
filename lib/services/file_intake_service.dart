import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import '../config/api_config.dart';

/// Universal file support, gated by model availability.
/// Every type is supported ONLY if `featureModels` has a model for it.
/// Video types are blocked: no video model exists by design.
class FileKind {
  final String feature; // featureModels key
  final String label;
  const FileKind(this.feature, this.label);
}

class FileIntakeService {
  static const maxChars = 60000;

  static const videoExts = {
    'mp4',
    'mov',
    'avi',
    'mkv',
    'webm',
    '3gp',
    'flv',
    'wmv',
    'm4v',
  };

  /// Extension -> required feature-model key.
  static const Map<String, FileKind> kinds = {
    // images (vision)
    'png': FileKind('imageFile', 'image'),
    'jpg': FileKind('imageFile', 'image'),
    'jpeg': FileKind('imageFile', 'image'),
    'gif': FileKind('imageFile', 'image'),
    'webp': FileKind('imageFile', 'image'),
    'bmp': FileKind('imageFile', 'image'),
    // docs
    'pdf': FileKind('pdfFile', 'PDF'),
    'txt': FileKind('docFile', 'text'),
    'md': FileKind('docFile', 'markdown'),
    'doc': FileKind('docFile', 'document'),
    'docx': FileKind('docFile', 'document'),
    'ppt': FileKind('pptFile', 'slides'),
    'pptx': FileKind('pptFile', 'slides'),
    'csv': FileKind('excelFile', 'spreadsheet'),
    'xlsx': FileKind('excelFile', 'spreadsheet'),
    'xls': FileKind('excelFile', 'spreadsheet'),
    // code / web
    'dart': FileKind('codeFile', 'code'),
    'py': FileKind('codeFile', 'code'),
    'js': FileKind('jsFile', 'code'),
    'jsx': FileKind('jsFile', 'code'),
    'ts': FileKind('codeFile', 'code'),
    'tsx': FileKind('codeFile', 'code'),
    'java': FileKind('codeFile', 'code'),
    'kt': FileKind('codeFile', 'code'),
    'go': FileKind('codeFile', 'code'),
    'rs': FileKind('codeFile', 'code'),
    'c': FileKind('codeFile', 'code'),
    'cpp': FileKind('codeFile', 'code'),
    'h': FileKind('codeFile', 'code'),
    'cs': FileKind('codeFile', 'code'),
    'rb': FileKind('codeFile', 'code'),
    'php': FileKind('codeFile', 'code'),
    'swift': FileKind('codeFile', 'code'),
    'sql': FileKind('codeFile', 'code'),
    'json': FileKind('codeFile', 'code'),
    'yaml': FileKind('codeFile', 'code'),
    'yml': FileKind('codeFile', 'code'),
    'toml': FileKind('codeFile', 'code'),
    'html': FileKind('htmlFile', 'code'),
    'css': FileKind('cssFile', 'code'),
    'xml': FileKind('codeFile', 'code'),
    'sh': FileKind('codeFile', 'code'),
    // audio (whisper)
    'mp3': FileKind('audioFile', 'audio'),
    'wav': FileKind('audioFile', 'audio'),
    'm4a': FileKind('audioFile', 'audio'),
    'ogg': FileKind('audioFile', 'audio'),
    'flac': FileKind('audioFile', 'audio'),
    // archives
    'zip': FileKind('zipFile', 'archive'),
  };

  static String extOf(String path) {
    final i = path.lastIndexOf('.');
    if (i < 0) return '';
    return path.substring(i + 1).toLowerCase();
  }

  /// Model backing this file, or null when unsupported.
  static String? modelFor(String path) {
    final ext = extOf(path);
    if (videoExts.contains(ext)) return null; // no video model
    final k = kinds[ext];
    if (k == null) return null;
    return featureModels[k.feature];
  }

  static bool isSupported(String path) => modelFor(path) != null;

  static bool isVideo(String path) => videoExts.contains(extOf(path));

  static bool isAudio(String path) {
    final ext = extOf(path);
    return const {'mp3', 'wav', 'm4a', 'ogg', 'flac'}.contains(ext);
  }

  static bool isImage(String path) {
    final ext = extOf(path);
    return const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(ext);
  }

  static String describe(String path) {
    final ext = extOf(path);
    if (isVideo(path)) {
      return 'Video (.$ext) is not supported — no video model is configured.';
    }
    final k = kinds[ext];
    if (k == null) return 'Unsupported file type (.$ext).';
    final m = featureModels[k.feature] ?? '';
    return '${k.label} (.$ext) → model $m';
  }

  static Future<String> readAsText(File f) async {
    if (isVideo(f.path)) {
      return '(Video files are not supported — no video model. '
          'Attach a screenshot for vision analysis instead.)';
    }
    final ext = extOf(f.path);
    if (ext == 'pdf') return _pdfToText(f);
    if (ext == 'xlsx' || ext == 'xls') return _spreadsheetToText(f);
    if (ext == 'zip') return _zipToText(f);
    if (ext == 'pptx' || ext == 'ppt') return _pptToText(f);
    if (ext == 'docx' || ext == 'doc') return _docToText(f);
    final bytes = await f.readAsBytes();
    var s = '';
    try {
      s = utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      s = latin1.decode(bytes, allowInvalid: true);
    }
    if (s.trim().isEmpty) return '(empty file)';
    return s.length > maxChars
        ? '${s.substring(0, maxChars)}\n…[truncated]'
        : s;
  }

  static Future<String> _pdfToText(File f) async {
    try {
      final bytes = await f.readAsBytes();
      final raw = latin1.decode(bytes, allowInvalid: true);
      final buf = StringBuffer();
      final re = RegExp(r'\((?:\\.|[^\\()])*\)|\<[0-9A-Fa-f\s]+\>');
      var count = 0;
      for (final m in re.allMatches(raw)) {
        var t = m.group(0) ?? '';
        if (t.startsWith('<')) {
          t = t.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
          if (t.length % 2 == 1) continue;
          try {
            final codes = <int>[];
            for (var i = 0; i < t.length; i += 2) {
              codes.add(int.parse(t.substring(i, i + 2), radix: 16));
            }
            t = latin1.decode(codes, allowInvalid: true);
          } catch (_) {
            continue;
          }
        } else {
          t = t.substring(1, t.length - 1);
          t = t.replaceAll(r'\n', '\n').replaceAll(r'\r', '\n');
          t = t.replaceAll(RegExp(r'\\(.)'), r'$1');
        }
        final clean = t.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (clean.length < 4) continue;
        if (clean.startsWith('%') || clean.contains('endobj')) continue;
        buf.writeln(clean);
        count++;
        if (buf.length > maxChars) break;
        if (count > 4000) break;
      }
      final out = buf.toString().trim();
      if (out.length < 20) {
        return '(PDF text extraction found little readable text — '
            'this PDF may be scanned/image-based. Attach it as screenshots '
            'for vision analysis instead.)';
      }
      return out.length > maxChars
          ? '${out.substring(0, maxChars)}\n…[truncated]'
          : out;
    } catch (e) {
      return '(PDF read failed: $e)';
    }
  }

  static Future<String> _spreadsheetToText(File f) async {
    try {
      final bytes = await f.readAsBytes();
      final vals = _extractXmlTextFromZip(
        bytes,
        entryFilter: (name) =>
            name.endsWith('.xml') &&
            (name.contains('sharedStrings') || name.contains('sheet')),
        tagRegExp: RegExp(r'<t[^>]*>([^<]{1,200})</t>'),
        limit: 2000,
      );
      if (vals.isEmpty) {
        final raw = latin1.decode(bytes, allowInvalid: true);
        final re = RegExp(r'<t[^>]*>([^<]{1,200})</t>');
        vals.addAll(
          re
              .allMatches(raw)
              .map((m) => (m.group(1) ?? '').trim())
              .where((s) => s.isNotEmpty)
              .take(2000),
        );
      }
      if (vals.isEmpty) return '(spreadsheet has no readable text)';
      final buf = StringBuffer('Spreadsheet text (${vals.length} cells):\n');
      for (var i = 0; i < vals.length; i += 8) {
        buf.writeln(vals.skip(i).take(8).join(' | '));
        if (buf.length > maxChars) break;
      }
      final out = buf.toString();
      return out.length > maxChars
          ? '${out.substring(0, maxChars)}\n…[truncated]'
          : out;
    } catch (e) {
      return '(spreadsheet read failed: $e)';
    }
  }

  static List<String> _extractXmlTextFromZip(
    List<int> bytes, {
    required bool Function(String name) entryFilter,
    required RegExp tagRegExp,
    int limit = 2000,
  }) {
    final vals = <String>[];
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      for (final file in archive) {
        if (!file.isFile || !entryFilter(file.name)) continue;
        final xml = utf8.decode(
          file.content as List<int>,
          allowMalformed: true,
        );
        for (final m in tagRegExp.allMatches(xml)) {
          final v = (m.group(1) ?? '').trim();
          if (v.isEmpty) continue;
          vals.add(v);
          if (vals.length >= limit) return vals;
        }
      }
    } catch (_) {}
    return vals;
  }

  static Future<String> _zipToText(File f) async {
    try {
      final bytes = await f.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      if (archive.isEmpty) return '(empty archive)';
      final buf = StringBuffer('Archive: ${archive.length} files\n');
      var shown = 0;
      for (final file in archive) {
        buf.writeln('- ${file.name} (${file.size} bytes)');
        if (file.isFile && _isTextName(file.name) && shown < 5) {
          try {
            final content = utf8.decode(
              file.content as List<int>,
              allowMalformed: true,
            );
            final snippet = content.length > 1500
                ? '${content.substring(0, 1500)}…'
                : content;
            buf.writeln('  ```\n  $snippet\n  ```');
            shown++;
          } catch (_) {}
        }
        if (buf.length > maxChars) break;
      }
      final out = buf.toString();
      return out.length > maxChars
          ? '${out.substring(0, maxChars)}\n…[truncated]'
          : out;
    } catch (e) {
      return '(archive read failed: $e)';
    }
  }

  static bool _isTextName(String name) {
    final ext = extOf(name);
    return kinds.containsKey(ext) && !isAudio(name) && !isImage(name);
  }

  static Future<String> _pptToText(File f) async {
    // pptx is a zip of slide XML; decompress slide XML entries for <a:t> runs.
    try {
      final bytes = await f.readAsBytes();
      final vals = _extractXmlTextFromZip(
        bytes,
        entryFilter: (name) => name.contains('ppt/slides/') && name.endsWith('.xml'),
        tagRegExp: RegExp(r'<a:t[^>]*>([^<]{1,300})</a:t>'),
        limit: 1000,
      );
      if (vals.isEmpty) return await _zipToText(f);
      final out = 'Slides text:\n${vals.join('\n')}';
      return out.length > maxChars
          ? '${out.substring(0, maxChars)}\n…[truncated]'
          : out;
    } catch (_) {
      return await _zipToText(f);
    }
  }

  static Future<String> _docToText(File f) async {
    try {
      final bytes = await f.readAsBytes();
      final vals = _extractXmlTextFromZip(
        bytes,
        entryFilter: (name) =>
            name == 'word/document.xml' ||
            (name.startsWith('word/') && name.endsWith('.xml')),
        tagRegExp: RegExp(r'<w:t[^>]*>([^<]{1,300})</w:t>'),
        limit: 2000,
      );
      if (vals.isNotEmpty) {
        final out = vals.join(' ');
        return out.length > maxChars
            ? '${out.substring(0, maxChars)}\n…[truncated]'
            : out;
      }
    } catch (_) {}
    // Plain-text fallback (covers .doc saved as text).
    final bytes = await f.readAsBytes();
    try {
      final s = utf8.decode(bytes, allowMalformed: true);
      final clean = s
          .replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (clean.length > 20) {
        return clean.length > maxChars
            ? '${clean.substring(0, maxChars)}\n…[truncated]'
            : clean;
      }
    } catch (_) {}
    return '(document has no readable text — try exporting as PDF)';
  }

  /// Split long docs into chunks for map-reduce QA/summarization.
  static List<String> chunk(String text, {int size = 6000}) {
    if (text.length <= size) return [text];
    final out = <String>[];
    var i = 0;
    while (i < text.length) {
      var end = (i + size < text.length) ? i + size : text.length;
      if (end < text.length) {
        final cut = text.lastIndexOf('\n\n', end);
        if (cut > i + 1000) end = cut;
      }
      out.add(text.substring(i, end));
      i = end;
      if (out.length >= 12) break;
    }
    return out;
  }

  /// Minimal CSV preview: rows x cols + first 10 rows.
  static String csvPreview(String text) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return '(empty spreadsheet)';
    List<String> split(String l) => l.split(',').map((e) => e.trim()).toList();
    final header = split(lines.first);
    final buf = StringBuffer();
    buf.writeln('Spreadsheet: ${lines.length} rows x ${header.length} cols');
    buf.writeln('Columns: ${header.join(' | ')}');
    for (final l in lines.skip(1).take(10)) {
      buf.writeln(split(l).join(' | '));
    }
    if (lines.length > 11) buf.writeln('…(${lines.length - 11} more rows)');
    return buf.toString();
  }
}
