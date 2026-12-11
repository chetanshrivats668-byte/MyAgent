import 'package:flutter/material.dart';
import '../services/skills_service.dart';

class SkillsScreen extends StatefulWidget {
  const SkillsScreen({super.key});
  @override
  State<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends State<SkillsScreen> {
  Map<String, String> _skills = {};
  final _name = TextEditingController();
  final _prompt = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _skills = await SkillsService.all();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Skills & workflows')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Save a reusable prompt as /<name>. Use it from chat.',
            style: TextStyle(fontSize: 12),
          ),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Skill name (e.g. reply)',
            ),
          ),
          TextField(
            controller: _prompt,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Prompt template (e.g. Reply politely to:)',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              if (_name.text.trim().isEmpty || _prompt.text.trim().isEmpty) {
                return;
              }
              await SkillsService.save(_name.text, _prompt.text);
              _name.clear();
              _prompt.clear();
              await _load();
            },
            child: const Text('Save skill'),
          ),
          const Divider(),
          for (final e in _skills.entries)
            ListTile(
              title: Text('/${e.key}'),
              subtitle: Text(
                e.value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                icon: const Icon(Icons.delete),
                onPressed: () async {
                  await SkillsService.delete(e.key);
                  await _load();
                },
              ),
            ),
          if (_skills.isEmpty)
            const Text(
              'No skills yet. Example: name=tweet, prompt=Write a viral tweet about:',
            ),
        ],
      ),
    );
  }
}
