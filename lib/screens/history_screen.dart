import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../models/agent_persona.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../services/export_service.dart';
import '../services/pdf_service.dart';
import '../services/storage_service.dart';

class HistoryScreen extends StatefulWidget {
  final List<Conversation> conversations;
  const HistoryScreen({super.key, required this.conversations});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _q = '';

  Future<bool> _confirmDelete(Conversation c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete chat?'),
        content: Text(
          'Delete "${c.title}" (${c.messages.length} messages)? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _deleteChat(Conversation c) async {
    await StorageService.deleteConversation(c.id);
    if (!mounted) return;
    setState(() => widget.conversations.removeWhere((x) => x.id == c.id));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Deleted "${c.title}".')));
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.conversations
        .where(
          (c) =>
              _q.isEmpty ||
              c.title.toLowerCase().contains(_q.toLowerCase()) ||
              c.messages.any(
                (m) => m.content.toLowerCase().contains(_q.toLowerCase()),
              ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (widget.conversations.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Delete all chats',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete all chats?'),
                    content: Text(
                      'This will permanently delete all ${widget.conversations.length} conversations.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Delete all'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await StorageService.clearAll();
                  if (!context.mounted) return;
                  setState(() => widget.conversations.clear());
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('All chats deleted.')),
                  );
                }
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Search chats'),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final c = items[i];
                return Dismissible(
                  key: ValueKey(c.id),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) => _confirmDelete(c),
                  background: Container(
                    color: Colors.redAccent,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: const Icon(
                      Icons.delete_outline,
                      color: Colors.white,
                    ),
                  ),
                  onDismissed: (_) => _deleteChat(c),
                  child: ListTile(
                    leading: Icon(
                      personaById(c.personaId).icon,
                      color: personaById(c.personaId).color,
                    ),
                    title: Text(
                      c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${personaById(c.personaId).name} - ${c.messages.length} msgs',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            c.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                            size: 18,
                          ),
                          onPressed: () async {
                            c.pinned = !c.pinned;
                            await StorageService.saveConversation(c);
                            setState(() {});
                          },
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'rename') {
                              final ctrl = TextEditingController(text: c.title);
                              final name = await showDialog<String>(
                                context: context,
                                builder: (_) => AlertDialog(
                                  title: const Text('Rename'),
                                  content: TextField(controller: ctrl),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, ctrl.text),
                                      child: const Text('Save'),
                                    ),
                                  ],
                                ),
                              );
                              if (name != null && name.isNotEmpty) {
                                c.title = name;
                                await StorageService.saveConversation(c);
                                setState(() {});
                              }
                            } else if (v == 'pdf') {
                              await PdfService.shareConversation(c);
                            } else if (v == 'share') {
                              await SharePlus.instance.share(
                                ShareParams(
                                  text:
                                      '${c.title}\n\n${c.messages.map((m) => '${m.isUser ? 'You' : 'AI'}: ${m.content}').join('\n\n')}',
                                ),
                              );
                            } else if (v == 'fork') {
                              // Thread/branch: fork conversation from here.
                              final forkId = const Uuid().v4();
                              final fork = Conversation(
                                id: forkId,
                                title: '${c.title} (branch)',
                                createdAt: DateTime.now(),
                                updatedAt: DateTime.now(),
                                personaId: c.personaId,
                                messages: c.messages
                                    .map(
                                      (m) => ChatMessage(
                                        id: const Uuid().v4(),
                                        conversationId: forkId,
                                        role: m.role,
                                        content: m.content,
                                        timestamp: m.timestamp,
                                        personaId: m.personaId,
                                        sources: m.sources,
                                        localImagePath: m.localImagePath,
                                        generatedImageUrl: m.generatedImageUrl,
                                        generatedFiles: m.generatedFiles,
                                      ),
                                    )
                                    .toList(),
                              );
                              await StorageService.saveConversation(fork);
                              widget.conversations.insert(0, fork);
                              setState(() {});
                            } else if (v == 'json') {
                              final err = await ExportService.shareTextFile(
                                '${c.title.replaceAll(' ', '_')}.json',
                                ExportService.exportJson([c.toMap()]),
                              );
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text(err)));
                              }
                            } else if (v == 'delete') {
                              if (await _confirmDelete(c)) {
                                await _deleteChat(c);
                              }
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename'),
                            ),
                            PopupMenuItem(
                              value: 'pdf',
                              child: Text('Export PDF'),
                            ),
                            PopupMenuItem(
                              value: 'share',
                              child: Text('Share text'),
                            ),
                            PopupMenuItem(
                              value: 'fork',
                              child: Text('Fork branch (thread)'),
                            ),
                            PopupMenuItem(
                              value: 'json',
                              child: Text('Export JSON (sync)'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    onTap: () => Navigator.pop(context, c),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
