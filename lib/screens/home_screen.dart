import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/agent_persona.dart';
import '../models/conversation.dart';
import '../models/project.dart';
import '../services/project_service.dart';
import '../services/storage_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/grok_blobs.dart';
import 'chat_screen.dart';
import 'history_screen.dart';
import 'jobs_screen.dart';
import 'projects_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onSignOut;
  final VoidCallback onThemeToggle;
  const HomeScreen({
    super.key,
    required this.onSignOut,
    required this.onThemeToggle,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _q = '';
  List<Conversation> _convs = [];
  List<Project> _projects = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _convs = StorageService.loadConversations();
    _projects = await ProjectService.all();
    if (mounted) setState(() {});
  }

  void _openChat({
    String? personaId,
    String? conversationId,
    bool openImageStudio = false,
    String? initialPrompt,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          onSignOut: widget.onSignOut,
          onThemeToggle: widget.onThemeToggle,
          initialPersonaId: personaId,
          openConversationId: conversationId,
          openImageStudio: openImageStudio,
          initialPrompt: initialPrompt,
        ),
      ),
    ).then((_) => _load());
  }

  String _time(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[dt.weekday - 1];
    }
    return '${dt.day}/${dt.month}';
  }

  Future<void> _promptSearch() async {
    final c = TextEditingController(text: _q);
    final q = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Filter chats'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Search titles or messages…',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        actions: [
          if (_q.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Clear'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    c.dispose();
    if (q != null) setState(() => _q = q);
  }

  Future<bool> _confirmDeleteChat(Conversation c) async {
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
    if (ok == true) {
      await StorageService.deleteConversation(c.id);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "${c.title}".')));
      }
      return true;
    }
    return false;
  }

  Future<void> _createProject() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New project'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Project name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    c.dispose();
    if (name != null && name.isNotEmpty) {
      await ProjectService.create(name);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final defaultPersonaId = StorageService.setting('defaultPersona', 'study');
    final filtered = _convs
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: MybotDrawer(
        conversations: _convs,
        currentConversationId: null,
        activePersonaId: defaultPersonaId,
        onNewChat: () => _openChat(),
        onSelectPersona: (id) => _openChat(personaId: id),
        onSelectConversation: (c) => _openChat(conversationId: c.id),
        onDeleteConversation: (c) {
          setState(() => _convs.removeWhere((x) => x.id == c.id));
        },
        onGenerateImage: () => _openChat(openImageStudio: true),
        onThemeToggle: widget.onThemeToggle,
        onSignOut: widget.onSignOut,
        onDataChanged: _load,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              // ── Top Bar ──────────────────────────────────────────────────
              Row(
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      icon: const Icon(Icons.menu_rounded),
                      tooltip: 'Open sidebar',
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                    ),
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/icon.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    AppConfig.appName,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      _q.isEmpty ? Icons.search : Icons.filter_alt_off,
                    ),
                    tooltip: 'Search chats',
                    onPressed: _promptSearch,
                  ),
                  IconButton(
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                    ),
                    tooltip: 'Toggle theme',
                    onPressed: widget.onThemeToggle,
                  ),
                  IconButton(
                    icon: const Icon(Icons.settings_outlined),
                    tooltip: 'Settings',
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                      _load();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Hero Command Card ────────────────────────────────────────
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF191F33), const Color(0xFF121622)]
                        : [const Color(0xFFEEF2FF), const Color(0xFFF8FAFC)],
                  ),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(child: GrokBlobs(opacity: 0.14)),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt,
                                  size: 14,
                                  color: AppTheme.accent,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Multi-Agent Workspace',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'What would you like to build or explore?',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _openChat(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surface.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: cs.outlineVariant),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.chat_bubble_outline,
                                    size: 18,
                                    color: cs.secondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Start a new conversation…',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: cs.secondary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: cs.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.arrow_forward,
                                      size: 15,
                                      color: cs.onPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _heroAction(
                                icon: Icons.auto_awesome,
                                label: 'Create Image',
                                color: const Color(0xFFEC4899),
                                onTap: () => _openChat(openImageStudio: true),
                              ),
                              _heroAction(
                                icon: Icons.travel_explore,
                                label: 'Deep Research',
                                color: const Color(0xFF3B82F6),
                                onTap: () =>
                                    _openChat(personaId: 'researcher'),
                              ),
                              _heroAction(
                                icon: Icons.code,
                                label: 'Code Studio',
                                color: const Color(0xFF14B8A6),
                                onTap: () => _openChat(personaId: 'coder'),
                              ),
                              _heroAction(
                                icon: Icons.edit_note,
                                label: 'Write',
                                color: const Color(0xFFF97316),
                                onTap: () => _openChat(personaId: 'writer'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Specialist Agents Carousel ───────────────────────────────
              _sectionTitle('Specialist Agents', '${personas.length}'),
              const SizedBox(height: 10),
              SizedBox(
                height: 124,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: personas.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final p = personas[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _openChat(personaId: p.id),
                      child: Container(
                        width: 146,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: cs.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: p.color,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    p.icon,
                                    color: Colors.white,
                                    size: 19,
                                  ),
                                ),
                                const Spacer(),
                                Icon(
                                  Icons.north_east,
                                  size: 15,
                                  color: cs.secondary,
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              p.tagline,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.secondary,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),

              // ── Recent Conversations ─────────────────────────────────────
              Row(
                children: [
                  _sectionTitle(
                    _q.isEmpty ? 'Recent Chats' : 'Matching Chats',
                    '${filtered.length}',
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      final picked = await Navigator.push<Conversation>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HistoryScreen(conversations: _convs),
                        ),
                      );
                      if (picked != null) {
                        _openChat(conversationId: picked.id);
                      } else {
                        _load();
                      }
                    },
                    child: const Text('See all'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (filtered.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 32,
                          color: cs.secondary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _q.isEmpty
                              ? 'No chats yet. Tap above to start a conversation.'
                              : 'No chats match "$_q".',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.secondary),
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final c in filtered.take(8))
                  Dismissible(
                    key: ValueKey('home_${c.id}'),
                    direction: DismissDirection.endToStart,
                    confirmDismiss: (_) => _confirmDeleteChat(c),
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      alignment: Alignment.centerRight,
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                      ),
                    ),
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: personaById(
                              c.personaId,
                            ).color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            personaById(c.personaId).icon,
                            color: personaById(c.personaId).color,
                            size: 21,
                          ),
                        ),
                        title: Row(
                          children: [
                            if (c.pinned)
                              const Padding(
                                padding: EdgeInsets.only(right: 5),
                                child: Icon(
                                  Icons.push_pin,
                                  size: 13,
                                  color: AppTheme.accent,
                                ),
                              ),
                            Expanded(
                              child: Text(
                                c.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _time(c.updatedAt),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.secondary,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.messages.isNotEmpty
                                      ? c.messages.last.content.replaceAll(
                                          '\n',
                                          ' ',
                                        )
                                      : 'Empty conversation',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.secondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${c.messages.length}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: cs.secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: PopupMenuButton<String>(
                          icon: Icon(
                            Icons.more_vert,
                            size: 19,
                            color: cs.secondary,
                          ),
                          tooltip: 'Chat options',
                          onSelected: (v) async {
                            if (v == 'pin') {
                              c.pinned = !c.pinned;
                              await StorageService.saveConversation(c);
                              await _load();
                            } else if (v == 'delete') {
                              await _confirmDeleteChat(c);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'pin',
                              child: Row(
                                children: [
                                  Icon(
                                    c.pinned
                                        ? Icons.push_pin_outlined
                                        : Icons.push_pin,
                                    size: 17,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(c.pinned ? 'Unpin' : 'Pin chat'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.delete_outline,
                                    size: 17,
                                    color: Colors.redAccent,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Delete chat',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        onTap: () => _openChat(conversationId: c.id),
                      ),
                    ),
                  ),
              const SizedBox(height: 14),

              // ── Projects ─────────────────────────────────────────────────
              Row(
                children: [
                  _sectionTitle('Projects', '${_projects.length}'),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Create project',
                    onPressed: _createProject,
                  ),
                  TextButton(
                    child: const Text('View all'),
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ProjectsScreen(),
                        ),
                      );
                      _load();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (_projects.isEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.folder_open),
                    title: const Text('No projects yet'),
                    subtitle: const Text(
                      'Tap + to organize saved AI outputs, images & files.',
                    ),
                    trailing: FilledButton(
                      onPressed: _createProject,
                      child: const Text('New'),
                    ),
                  ),
                )
              else
                for (final p in _projects.take(4))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.folder_outlined,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                      title: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('${p.artifacts.length} saved items'),
                      trailing: Text(
                        _time(p.updatedAt),
                        style: TextStyle(fontSize: 12, color: cs.secondary),
                      ),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProjectDetailScreen(project: p),
                          ),
                        );
                        _load();
                      },
                    ),
                  ),
              const SizedBox(height: 10),

              // ── Automations Banner ───────────────────────────────────────
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.smart_toy_outlined,
                      color: AppTheme.accent,
                    ),
                  ),
                  title: const Text(
                    'Automations & Plugins',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Scheduled jobs & autonomous tools with consent controls',
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 15),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const JobsScreen()),
                    );
                    _load();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, String badge) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            badge,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: cs.secondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _heroAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
