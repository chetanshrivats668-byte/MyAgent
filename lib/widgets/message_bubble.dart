import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/agent_persona.dart';
import '../models/chat_message.dart';
import '../services/export_service.dart';
import '../services/pollinations_service.dart';
import 'code_block.dart';
import 'image_gen_animation.dart';
import 'source_list.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onCopy;
  final VoidCallback? onRetry;
  final VoidCallback? onConfigureGatewayKey;
  final VoidCallback? onSpeak;
  final VoidCallback? onSaveToProject;
  final VoidCallback? onDelete;
  final bool speaking;
  const MessageBubble({
    super.key,
    required this.message,
    this.onCopy,
    this.onRetry,
    this.onConfigureGatewayKey,
    this.onSpeak,
    this.onSaveToProject,
    this.onDelete,
    this.speaking = false,
  });

  bool get _isFileLike {
    final c = message.content;
    return message.generatedImageUrl != null ||
        message.localImagePath != null ||
        c.contains('```') ||
        RegExp(
          r'\.(pdf|pptx?|xlsx?|csv|png|jpe?g|mp3|wav|zip|html|js|css)\b',
          caseSensitive: false,
        ).hasMatch(c);
  }

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final bubbleColor = isUser
        ? (isDark ? Colors.white : const Color(0xFF111318))
        : cs.surface;
    final textColor = isUser
        ? (isDark ? Colors.black : Colors.white)
        : cs.onSurface;
    final p = personaById(message.personaId);
    final hh = message.timestamp.hour.toString().padLeft(2, '0');
    final mm = message.timestamp.minute.toString().padLeft(2, '0');

    Widget bubble = Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.86,
        ),
        decoration: BoxDecoration(
          color: bubbleColor,
          border: isUser ? null : Border.all(color: cs.outlineVariant),
          boxShadow: isUser || isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 5),
            bottomRight: Radius.circular(isUser ? 5 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: p.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(p.icon, size: 12, color: p.color),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      p.name,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: textColor.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$hh:$mm',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: textColor.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            if (isUser)
              SelectableText(
                message.content,
                style: TextStyle(color: textColor, fontSize: 14.5),
              )
            else
              MarkdownBody(
                data: message.content,
                selectable: true,
                builders: {'pre': CodeBlockBuilder()},
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(color: textColor, fontSize: 14.5, height: 1.45),
                  h1: TextStyle(
                    color: textColor,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  h2: TextStyle(
                    color: textColor,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  h3: TextStyle(
                    color: textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  a: const TextStyle(
                    color: Color(0xFF4C8DFF),
                    decoration: TextDecoration.underline,
                  ),
                  blockquote: TextStyle(
                    color: textColor.withValues(alpha: 0.8),
                    fontStyle: FontStyle.italic,
                  ),
                  code: TextStyle(
                    backgroundColor: isDark
                        ? const Color(0xFF1D2230)
                        : const Color(0xFFE8EAED),
                    fontFamily: 'monospace',
                    fontSize: 13,
                  ),
                ),
                onTapLink: (text, href, title) async {
                  if (href == null) return;
                  final uri = Uri.tryParse(href);
                  if (uri == null) return;
                  try {
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  } catch (_) {}
                },
              ),
            if (message.localImagePath != null &&
                message.generatedImageUrl == null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Image attached',
                  style: TextStyle(
                    fontSize: 11,
                    color: textColor.withValues(alpha: 0.7),
                  ),
                ),
              ),
            if (message.generatedImageUrl != null)
              _GeneratedImageCard(
                url: message.generatedImageUrl!,
                localPath: message.localImagePath,
                textColor: textColor,
              ),
            SourceList(sources: message.sources),
            if (!isUser && _isFileLike)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Long-press to save to a project',
                  style: TextStyle(
                    fontSize: 11,
                    color: textColor.withValues(alpha: 0.55),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            if (message.hasError)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  message.error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 0,
              children: [
                if (onCopy != null)
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    color: textColor.withValues(alpha: 0.6),
                    onPressed: onCopy,
                    tooltip: 'Copy',
                  ),
                if (!isUser && onSpeak != null)
                  IconButton(
                    icon: Icon(
                      speaking ? Icons.stop : Icons.volume_up,
                      size: 16,
                    ),
                    color: textColor.withValues(alpha: 0.6),
                    onPressed: onSpeak,
                    tooltip: 'Read aloud',
                  ),
                if (!isUser && onSaveToProject != null)
                  IconButton(
                    icon: const Icon(Icons.folder_open, size: 16),
                    color: textColor.withValues(alpha: 0.6),
                    onPressed: onSaveToProject,
                    tooltip: 'Save to project',
                  ),
                if (onDelete != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 16),
                    color: textColor.withValues(alpha: 0.6),
                    onPressed: onDelete,
                    tooltip: 'Delete message',
                  ),
                if (message.hasError && onRetry != null)
                  TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Retry', style: TextStyle(fontSize: 12)),
                  ),
                if (message.hasError &&
                    (message.error ?? '').contains('401') &&
                    onConfigureGatewayKey != null)
                  TextButton.icon(
                    onPressed: onConfigureGatewayKey,
                    icon: const Icon(Icons.vpn_key_outlined, size: 16),
                    label: const Text(
                      'Set Gateway Key',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    if (!isUser && onSaveToProject != null) {
      return GestureDetector(onLongPress: onSaveToProject, child: bubble);
    }
    return bubble;
  }
}

class _GeneratedImageCard extends StatefulWidget {
  final String url;
  final String? localPath;
  final Color textColor;

  const _GeneratedImageCard({
    required this.url,
    required this.localPath,
    required this.textColor,
  });

  @override
  State<_GeneratedImageCard> createState() => _GeneratedImageCardState();
}

class _GeneratedImageCardState extends State<_GeneratedImageCard> {
  bool _busy = false;
  int _reloadTick = 0;

  bool get _hasLocalFile =>
      widget.localPath != null && File(widget.localPath!).existsSync();

  Future<void> _shareOrSave() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_hasLocalFile) {
        final err = await ExportService.sharePath(
          widget.localPath!,
          text: 'Generated via Pollinations AI',
        );
        if (err != null && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(err)));
        }
      } else {
        final bytes = await PollinationsService().downloadImageBytes(widget.url);
        final err = await ExportService.shareBytes(
          'pollinations_${DateTime.now().millisecondsSinceEpoch}.jpg',
          bytes,
        );
        if (err != null && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(err)));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Save/share failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(widget.url);
    if (uri == null) return;
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _openFullScreen() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: _buildImage(inDialog: true),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.share, color: Colors.white),
                      tooltip: 'Save / Share',
                      onPressed: _shareOrSave,
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImage({bool inDialog = false}) {
    if (_hasLocalFile) {
      return Image.file(
        File(widget.localPath!),
        fit: inDialog ? BoxFit.contain : BoxFit.cover,
      );
    }
    return Image.network(
      widget.url,
      key: ValueKey('${widget.url}#$_reloadTick'),
      fit: inDialog ? BoxFit.contain : BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const ImageGenAnimation();
      },
      errorBuilder: (context, error, stackTrace) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: widget.textColor.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Could not load preview in-app.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: widget.textColor,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _reloadTick++),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
                TextButton.icon(
                  onPressed: _openExternal,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open URL'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: _openFullScreen,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _buildImage(),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: _busy ? null : _shareOrSave,
                icon: _busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download, size: 15),
                label: const Text(
                  'Save / Share',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: widget.url));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Image URL copied')),
                  );
                },
                icon: const Icon(Icons.link, size: 15),
                label: const Text('Copy URL', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
