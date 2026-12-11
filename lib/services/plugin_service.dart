import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'device_action_service.dart';
import 'device_plugins.dart';
import 'export_service.dart';
import 'file_intake_service.dart';
import 'mail_service.dart';
import 'memory_service.dart';
import 'notify_service.dart';
import 'nvidia_service.dart';
import 'pollinations_service.dart';
import 'pptx_service.dart';
import 'reminder_service.dart';
import 'storage_service.dart';
import 'web_search_service.dart';

/// Result of one plugin run. [filePath] lets background jobs hand files
/// to notifications/logs instead of share sheets (no UI headless).
class PluginResult {
  final bool ok;
  final String message;
  final String? filePath;
  PluginResult({required this.ok, required this.message, this.filePath});
}

/// One automation capability. Pure Dart — runs in UI and in the
/// background isolate. Side-effect plugins default to approval-required;
/// the user explicitly opts into auto-run per plugin (consent toggle).
abstract class ToolPlugin {
  String get id;
  String get title;
  String get description;

  /// Example TOOL line for the LLM, e.g. `send_email {"to":"..."}`.
  String get usage;

  /// Default when the user never toggled this plugin. Read-only/builders
  /// default true; external side effects (email/dialer) default false.
  bool get autoByDefault;

  Future<PluginResult> run(Map<String, String> args);
}

class WebSearchPlugin extends ToolPlugin {
  @override
  String get id => 'web_search';
  @override
  String get title => 'Web search';
  @override
  String get description => 'Live web search across providers.';
  @override
  String get usage => 'web_search {"query":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final q = (args['query'] ?? '').trim();
    if (q.isEmpty) return PluginResult(ok: false, message: 'query missing');
    try {
      final r = await WebSearchService().search(q);
      final buf = StringBuffer();
      for (var i = 0; i < r.length && i < 6; i++) {
        buf.writeln('[${i + 1}] ${r[i].title}\n${r[i].url}');
      }
      return PluginResult(ok: true, message: buf.toString().trim());
    } catch (e) {
      return PluginResult(ok: false, message: 'search failed: $e');
    }
  }
}

class GenerateImagePlugin extends ToolPlugin {
  @override
  String get id => 'generate_image';
  @override
  String get title => 'Generate image';
  @override
  String get description => 'Text-to-image via Pollinations AI.';
  @override
  String get usage =>
      'generate_image {"prompt":"...", "model":"flux", "size":"1024x1024"}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final p = (args['prompt'] ?? '').trim();
    if (p.isEmpty) return PluginResult(ok: false, message: 'prompt missing');
    try {
      final res = await PollinationsService().generateImage(
        prompt: p,
        model: args['model'],
        size: args['size'],
        negativePrompt: args['negative'],
        enhance: args['enhance'] == null
            ? null
            : args['enhance']!.toLowerCase() == 'true',
      );
      return PluginResult(ok: true, message: res.url);
    } catch (e) {
      return PluginResult(ok: false, message: 'image failed: $e');
    }
  }
}

class BuildPptxPlugin extends ToolPlugin {
  @override
  String get id => 'build_pptx';
  @override
  String get title => 'Build PowerPoint';
  @override
  String get description => 'AI outline → real .pptx file.';
  @override
  String get usage => 'build_pptx {"topic":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final topic = (args['topic'] ?? '').trim();
    if (topic.isEmpty) return PluginResult(ok: false, message: 'topic missing');
    try {
      final ai = NvidiaService();
      final outline = await ai.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'You design slide decks. Reply in EXACTLY this format, 4-8 slides:\n'
                'SLIDE: <title>\n- <bullet>\n- <bullet>\n'
                '(blank line between slides). Short titles, 3-5 crisp bullets each. No other text.',
          },
          {'role': 'user', 'content': 'Slide deck on:\n\n$topic'},
        ],
        maxTokens: 2048,
      );
      var slides = PptxService.parseSlides(outline);
      if (slides.isEmpty) {
        slides = [
          PptxSlide(
            title: topic,
            bullets: [
              outline.length > 400 ? '${outline.substring(0, 400)}…' : outline,
            ],
          ),
        ];
      }
      final bytes = PptxService.build(topic, slides);
      final dir = await getTemporaryDirectory();
      final safe = topic
          .replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');
      final path = '${dir.path}/${safe.isEmpty ? 'deck' : safe}.pptx';
      await File(path).writeAsBytes(bytes);
      return PluginResult(
        ok: true,
        message: 'PPTX built (${slides.length} slides): $path',
        filePath: path,
      );
    } catch (e) {
      return PluginResult(ok: false, message: 'pptx failed: $e');
    }
  }
}

class BuildSheetPlugin extends ToolPlugin {
  @override
  String get id => 'build_sheet';
  @override
  String get title => 'Build spreadsheet';
  @override
  String get description => 'Topic → CSV file (opens in Excel/Sheets).';
  @override
  String get usage => 'build_sheet {"topic":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final topic = (args['topic'] ?? '').trim();
    if (topic.isEmpty) return PluginResult(ok: false, message: 'topic missing');
    try {
      final csv = await NvidiaService().complete(
        messages: [
          {
            'role': 'system',
            'content':
                'Output ONLY valid CSV (comma-separated, first row = headers). '
                'No fences, no explanation — raw CSV only.',
          },
          {'role': 'user', 'content': topic},
        ],
        maxTokens: 2048,
      );
      final clean = csv.replaceAll('```csv', '').replaceAll('```', '').trim();
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/sheet_${DateTime.now().millisecondsSinceEpoch}.csv';
      await File(path).writeAsString(clean);
      return PluginResult(
        ok: true,
        message: 'CSV built: $path',
        filePath: path,
      );
    } catch (e) {
      return PluginResult(ok: false, message: 'sheet failed: $e');
    }
  }
}

class SendEmailPlugin extends ToolPlugin {
  @override
  String get id => 'send_email';
  @override
  String get title => 'Send email (auto)';
  @override
  String get description =>
      'Sends email by itself via SMTP (needs Gmail App Password in Settings).';
  @override
  String get usage => 'send_email {"to":"...","subject":"...","body":"..."}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final to = (args['to'] ?? '').trim();
    if (to.isEmpty || !to.contains('@')) {
      return PluginResult(ok: false, message: 'valid "to" address missing');
    }
    try {
      final id = await MailService.send(
        to: to,
        subject: (args['subject'] ?? '').trim(),
        body: (args['body'] ?? '').trim(),
      );
      return PluginResult(ok: true, message: 'Email sent to $to ($id)');
    } catch (e) {
      return PluginResult(ok: false, message: e.toString());
    }
  }
}

class ComposeEmailPlugin extends ToolPlugin {
  @override
  String get id => 'compose_email';
  @override
  String get title => 'Compose email (manual)';
  @override
  String get description => 'Opens the mail app prefilled (needs one tap).';
  @override
  String get usage => 'compose_email {"to":"...","subject":"...","body":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final err = await DeviceActionService.composeEmail(
      to: (args['to'] ?? '').trim(),
      subject: (args['subject'] ?? '').trim(),
      body: (args['body'] ?? '').trim(),
    );
    if (err != null) return PluginResult(ok: false, message: err);
    return PluginResult(ok: true, message: 'Mail app opened.');
  }
}

class OpenDialerPlugin extends ToolPlugin {
  @override
  String get id => 'open_dialer';
  @override
  String get title => 'Open dialer';
  @override
  String get description => 'Prefills the dialer (never auto-calls).';
  @override
  String get usage => 'open_dialer {"number":"..."}';
  @override
  bool get autoByDefault => false;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final err = await DeviceActionService.openDialer(
      number: (args['number'] ?? '').trim().isEmpty
          ? null
          : (args['number'] ?? '').trim(),
    );
    if (err != null) return PluginResult(ok: false, message: err);
    return PluginResult(ok: true, message: 'Dialer opened.');
  }
}

class RememberPlugin extends ToolPlugin {
  @override
  String get id => 'remember';
  @override
  String get title => 'Remember fact';
  @override
  String get description => 'Saves to long-term memory.';
  @override
  String get usage => 'remember {"fact":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final f = (args['fact'] ?? '').trim();
    if (f.isEmpty) return PluginResult(ok: false, message: 'fact missing');
    await MemoryService.remember(f);
    return PluginResult(ok: true, message: 'Remembered.');
  }
}

class RemindPlugin extends ToolPlugin {
  @override
  String get id => 'remind';
  @override
  String get title => 'Schedule reminder';
  @override
  String get description => 'One-shot reminder + notification.';
  @override
  String get usage => 'remind {"when":"in 10m ...","text":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final at = ReminderService.parseWhen((args['when'] ?? '').trim());
    final text = (args['text'] ?? '').trim();
    if (at == null || text.isEmpty) {
      return PluginResult(ok: false, message: 'need when + text');
    }
    await ReminderService.schedule(text: text, at: at);
    return PluginResult(ok: true, message: 'Reminder set for $at.');
  }
}

class NotifyPlugin extends ToolPlugin {
  @override
  String get id => 'notify';
  @override
  String get title => 'Notify me';
  @override
  String get description => 'Shows a system notification.';
  @override
  String get usage => 'notify {"title":"...","body":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    await NotifyService.show(
      (args['title'] ?? 'Mybot').trim(),
      (args['body'] ?? '').trim(),
    );
    return PluginResult(ok: true, message: 'Notified.');
  }
}

class CreateEventPlugin extends ToolPlugin {
  @override
  String get id => 'create_event';
  @override
  String get title => 'Calendar event file';
  @override
  String get description => 'Builds an .ics file for the calendar.';
  @override
  String get usage => 'create_event {"title":"...","notes":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final ics = DeviceActionService.buildIcs(
      title: (args['title'] ?? 'Mybot event').trim(),
      notes: (args['notes'] ?? '').trim(),
    );
    final err = await ExportService.shareTextFile('event.ics', ics);
    if (err != null) return PluginResult(ok: false, message: err);
    return PluginResult(ok: true, message: 'event.ics ready.');
  }
}

class AnalyzeFilePlugin extends ToolPlugin {
  @override
  String get id => 'analyze_file';
  @override
  String get title => 'Analyze file';
  @override
  String get description => 'Extracts readable text from a file path.';
  @override
  String get usage => 'analyze_file {"path":"..."}';
  @override
  bool get autoByDefault => true;

  @override
  Future<PluginResult> run(Map<String, String> args) async {
    final path = (args['path'] ?? '').trim();
    if (path.isEmpty) return PluginResult(ok: false, message: 'path missing');
    final f = File(path);
    if (!await f.exists()) {
      return PluginResult(ok: false, message: 'file not found');
    }
    final model = FileIntakeService.modelFor(path);
    if (model == null) {
      return PluginResult(ok: false, message: FileIntakeService.describe(path));
    }
    final text = await FileIntakeService.readAsText(f);
    final shown = text.length > 4000
        ? '${text.substring(0, 4000)}…[truncated]'
        : text;
    return PluginResult(ok: true, message: shown);
  }
}

/// Central registry. New plugins = one class + one line in [all].
class PluginService {
  static List<ToolPlugin> all() => [
    WebSearchPlugin(),
    GenerateImagePlugin(),
    BuildPptxPlugin(),
    BuildSheetPlugin(),
    SendEmailPlugin(),
    ComposeEmailPlugin(),
    OpenDialerPlugin(),
    RememberPlugin(),
    RemindPlugin(),
    NotifyPlugin(),
    CreateEventPlugin(),
    AnalyzeFilePlugin(),
    DeviceRenamePlugin(),
    HotspotPlugin(),
    InternetStatusPlugin(),
    FlashlightPlugin(),
    BatteryPlugin(),
    DeviceInfoPlugin(),
    BluetoothPlugin(),
  ];

  static ToolPlugin? byId(String id) {
    for (final p in all()) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Per-plugin auto-run consent. Side-effect plugins default OFF.
  static bool autoEnabled(ToolPlugin p) =>
      StorageService.setting('pluginAuto_${p.id}', p.autoByDefault);

  static Future<void> setAuto(String id, bool v) =>
      StorageService.setSetting('pluginAuto_$id', v);

  /// Prompt block for the LLM router.
  static String describeForLLM() {
    final buf = StringBuffer(
      'Available tools (reply with lines like: TOOL: web_search {"query":"..."});\n',
    );
    for (final p in all()) {
      buf.writeln('- ${p.usage} — ${p.description}');
    }
    return buf.toString();
  }
}
