import '../config/api_config.dart';
import 'nvidia_service.dart';
import 'plugin_service.dart';

/// LLM-driven tool calling (emulated, no vendor lock-in) + multi-step planner.
/// The model outputs `TOOL: name {json-args}` lines; the app parses and
/// executes with user approval (or plugin auto-consent). Tool list is the
/// plugin registry — adding a plugin automatically teaches the router.
class ToolRouterService {
  final NvidiaService ai;
  ToolRouterService({NvidiaService? ai}) : ai = ai ?? NvidiaService();

  static String get toolsDescription => PluginService.describeForLLM();

  static final _toolRe = RegExp(r'TOOL:\s*([a-z_]+)\s*(\{.*\})?');

  /// Returns parsed tool calls from model text.
  static List<ToolCall> parseCalls(String text) {
    final out = <ToolCall>[];
    for (final m in _toolRe.allMatches(text)) {
      out.add(
        ToolCall(name: m.group(1) ?? '', argsJson: (m.group(2) ?? '{}').trim()),
      );
    }
    return out;
  }

  Future<String> route(
    String userText, {
    String? evidence,
    String? memory,
    String? modelOverride,
  }) async {
    final sys =
        'You are a tool-using agent. $toolsDescription'
        'Use tools when they help. Otherwise answer directly. '
        'Never claim to have executed anything — just emit TOOL lines.';
    final user = evidence != null && evidence.isNotEmpty
        ? '$userText\n\n[Evidence]:\n$evidence${memory != null && memory.isNotEmpty ? '\n\n[Memory]:\n$memory' : ''}'
        : userText;
    return ai.complete(
      messages: [
        {'role': 'system', 'content': sys},
        {'role': 'user', 'content': user},
      ],
      modelOverride: modelOverride ?? nvidiaModel,
      maxTokens: 1200,
    );
  }

  /// Planner: returns 3-6 concrete steps for a task.
  Future<List<String>> plan(String task, {String? modelOverride}) async {
    try {
      final r = await ai.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'Break the task into 3-6 short numbered steps. One per line. No extra commentary.',
          },
          {'role': 'user', 'content': task},
        ],
        modelOverride: modelOverride ?? nvidiaModel,
        maxTokens: 400,
      );
      final steps = r
          .split('\n')
          .map((e) => e.replaceAll(RegExp(r'^[\d\-\*\.\s]+'), '').trim())
          .where((e) => e.isNotEmpty)
          .take(6)
          .toList();
      if (steps.length >= 2) return steps;
    } catch (_) {}
    return [
      'Understand: $task',
      'Research key facts',
      'Draft answer',
      'Verify and finalize',
    ];
  }
}

class ToolCall {
  final String name;
  final String argsJson;
  ToolCall({required this.name, required this.argsJson});
}
