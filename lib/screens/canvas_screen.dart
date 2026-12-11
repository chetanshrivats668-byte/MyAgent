import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/api_config.dart';
import '../services/export_service.dart';
import '../services/nvidia_service.dart';
import '../services/pdf_service.dart';

/// Writing canvas + document editing (feature #41).
class CanvasScreen extends StatefulWidget {
  const CanvasScreen({super.key});
  @override
  State<CanvasScreen> createState() => _CanvasScreenState();
}

class _CanvasScreenState extends State<CanvasScreen> {
  final _ctrl = TextEditingController();
  final _ai = NvidiaService();
  bool _busy = false;

  Future<void> _run(String sys, String label) async {
    if (_ctrl.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await _ai.complete(
        messages: [
          {'role': 'system', 'content': sys},
          {'role': 'user', 'content': _ctrl.text},
        ],
        modelOverride: nvidiaWritingModel,
        maxTokens: 1800,
      );
      setState(() => _ctrl.text = r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$label failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Writing canvas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Copy',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _ctrl.text));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Copied')));
            },
          ),
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share as file',
            onPressed: () async {
              final err = await ExportService.shareTextFile(
                'canvas.md',
                _ctrl.text,
              );
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(err)));
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Export PDF',
            onPressed: () async {
              final err = await PdfService.shareNotes('Canvas document', [
                'Document',
                _ctrl.text,
              ]);
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(err)));
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          'Rewrite preserving meaning, improving clarity.',
                          'Rewrite',
                        ),
                  child: const Text('Rewrite'),
                ),
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          'Expand with detail, examples, and structure.',
                          'Expand',
                        ),
                  child: const Text('Expand'),
                ),
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          'Shorten to half length, keep key points.',
                          'Shorten',
                        ),
                  child: const Text('Shorten'),
                ),
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          'Summarize with bullets + one-line TL;DR.',
                          'Summarize',
                        ),
                  child: const Text('Summarize'),
                ),
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () =>
                            _run('Fix grammar and tone. Keep voice.', 'Polish'),
                  child: const Text('Polish'),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _ctrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: const InputDecoration(
                  hintText: 'Write or paste your document here…',
                  alignLabelWithHint: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
