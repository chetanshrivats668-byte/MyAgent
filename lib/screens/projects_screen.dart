import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/project.dart';
import '../services/project_service.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});
  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  List<Project> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _items = await ProjectService.all();
    if (mounted) setState(() {});
  }

  Future<void> _create() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) {
        final c = TextEditingController();
        return AlertDialog(
          title: const Text('New project'),
          content: TextField(
            controller: c,
            decoration: const InputDecoration(labelText: 'Project name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, c.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    if (name != null && name.isNotEmpty) {
      await ProjectService.create(name);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Projects'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Create project',
            onPressed: _create,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _create,
        tooltip: 'Create project',
        child: const Icon(Icons.add),
      ),
      body: _items.isEmpty
          ? const Center(
              child: Text(
                'No projects yet.\nTap + to create one.',
                textAlign: TextAlign.center,
              ),
            )
          : ListView.builder(
              itemCount: _items.length,
              itemBuilder: (_, i) {
                final p = _items[i];
                return Dismissible(
                  key: ValueKey(p.id),
                  background: Container(color: Colors.red),
                  onDismissed: (_) async {
                    await ProjectService.delete(p.id);
                    await _load();
                  },
                  child: ListTile(
                    leading: const Icon(Icons.folder),
                    title: Text(p.name),
                    subtitle: Text(
                      '${p.artifacts.length} saved items • ${p.updatedAt.toLocal().toString().split('.').first}',
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProjectDetailScreen(project: p),
                        ),
                      );
                      await _load();
                    },
                  ),
                );
              },
            ),
    );
  }
}

class ProjectDetailScreen extends StatefulWidget {
  final Project project;
  const ProjectDetailScreen({super.key, required this.project});

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  late Project _p;

  @override
  void initState() {
    super.initState();
    _p = widget.project;
  }

  Future<void> _refresh() async {
    final all = await ProjectService.all();
    final found = all.where((e) => e.id == _p.id);
    if (found.isNotEmpty && mounted) {
      setState(() => _p = found.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_p.name)),
      body: _p.artifacts.isEmpty
          ? const Center(
              child: Text(
                'Empty project.\nLong-press any AI output in chat to save it here.',
                textAlign: TextAlign.center,
              ),
            )
          : ListView.builder(
              itemCount: _p.artifacts.length,
              itemBuilder: (_, i) {
                final a = _p.artifacts[i];
                return Dismissible(
                  key: ValueKey(a.id),
                  background: Container(color: Colors.red),
                  onDismissed: (_) async {
                    await ProjectService.removeArtifact(_p.id, a.id);
                    await _refresh();
                  },
                  child: Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: ListTile(
                      leading: Icon(
                        a.kind == 'image'
                            ? Icons.image
                            : a.kind == 'file'
                            ? Icons.attach_file
                            : Icons.description,
                      ),
                      title: Text(
                        a.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '[${a.kind}] ${a.content.length > 120 ? '${a.content.substring(0, 120)}…' : a.content}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: a.content));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied')),
                          );
                        },
                      ),
                      onTap: () {
                        final hasLocalImg =
                            a.filePath != null &&
                            File(a.filePath!).existsSync();
                        final hasImg =
                            a.kind == 'image' &&
                            (hasLocalImg || (a.url ?? '').isNotEmpty);
                        showDialog(
                          context: context,
                          builder: (_) => AlertDialog(
                            title: Text(a.title),
                            content: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (hasImg) ...[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: hasLocalImg
                                          ? Image.file(
                                              File(a.filePath!),
                                              fit: BoxFit.contain,
                                            )
                                          : Image.network(
                                              a.url!,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, _, _) =>
                                                  const Text(
                                                    'Image preview unavailable.',
                                                  ),
                                            ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  if (a.content.isNotEmpty || a.url != null)
                                    SelectableText(
                                      a.content +
                                          (a.url != null ? '\n\n${a.url}' : ''),
                                    ),
                                ],
                              ),
                            ),
                            actions: [
                              if (hasLocalImg)
                                TextButton(
                                  onPressed: () => SharePlus.instance.share(
                                    ShareParams(
                                      files: [XFile(a.filePath!)],
                                      text: a.title,
                                    ),
                                  ),
                                  child: const Text('Share'),
                                )
                              else if ((a.url ?? '').isNotEmpty ||
                                  a.content.isNotEmpty)
                                TextButton(
                                  onPressed: () => SharePlus.instance.share(
                                    ShareParams(
                                      text: a.url ?? a.content,
                                      subject: a.title,
                                    ),
                                  ),
                                  child: const Text('Share'),
                                ),
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}
