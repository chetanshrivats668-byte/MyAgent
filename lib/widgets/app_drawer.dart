import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/agent_persona.dart';
import '../models/conversation.dart';
import '../screens/canvas_screen.dart';
import '../screens/history_screen.dart';
import '../screens/jobs_screen.dart';
import '../screens/projects_screen.dart';
import '../screens/reminders_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/skills_screen.dart';
import '../screens/terminal_screen.dart';
import '../services/job_service.dart';
import '../services/memory_service.dart';
import '../services/pollinations_service.dart';
import '../services/project_service.dart';
import '../services/reminder_service.dart';
import '../services/skills_service.dart';
import '../services/storage_service.dart';

/// Detailed left navigation sidebar shared by HomeScreen and ChatScreen.
class MybotDrawer extends StatefulWidget {
  final List<Conversation> conversations;
  final String? currentConversationId;
  final String activePersonaId;
  final VoidCallback onNewChat;
  final ValueChanged<String> onSelectPersona;
  final ValueChanged<Conversation> onSelectConversation;
  final ValueChanged<Conversation>? onDeleteConversation;
  final VoidCallback? onGenerateImage;
  final VoidCallback onThemeToggle;
  final VoidCallback onSignOut;
  final VoidCallback? onDataChanged;

  const MybotDrawer({
    super.key,
    required this.conversations,
    required this.currentConversationId,
    required this.activePersonaId,
    required this.onNewChat,
    required this.onSelectPersona,
    required this.onSelectConversation,
    this.onDeleteConversation,
    this.onGenerateImage,
    required this.onThemeToggle,
    required this.onSignOut,
    this.onDataChanged,
  });

  @override
  State<MybotDrawer> createState() => _MybotDrawerState();
}

class _MybotDrawerState extends State<MybotDrawer> {
  String _query = '';
  int _projectCount = 0;
  int _jobCount = 0;
  int _skillCount = 0;
  int _reminderCount = 0;
  int _memoryCount = 0;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final projects = await ProjectService.all();
      final jobs = await JobService.all();
      final skills = await SkillsService.all();
      final reminders = await ReminderService.all();
      final memories = await MemoryService.facts();
      if (!mounted) return;
      setState(() {
        _projectCount = projects.length;
        _jobCount = jobs.where((j) => j.enabled).length;
        _skillCount = skills.length;
        _reminderCount = reminders.where((r) => r['done'] != true).length;
        _memoryCount = memories.length;
      });
    } catch (_) {}
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays == 1) return '1d';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${dt.day}/${dt.month}';
  }

  Future<void> _createProject() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New project'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Project name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await ProjectService.create(name);
      await _loadStats();
      widget.onDataChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Project "$name" created.')));
      }
    }
  }

  Future<void> _confirmDeleteChat(Conversation c) async {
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
      widget.onDeleteConversation?.call(c);
      widget.onDataChanged?.call();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "${c.title}".')));
      }
    }
  }

  Future<void> _openRoute(Widget screen) async {
    Navigator.pop(context);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    widget.onDataChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final activePersona = personaById(widget.activePersonaId);
    final q = _query.trim().toLowerCase();
    final filtered = widget.conversations.where((c) {
      if (q.isEmpty) return true;
      return c.title.toLowerCase().contains(q) ||
          c.messages.any((m) => m.content.toLowerCase().contains(q));
    }).toList();
    final pinned = filtered.where((c) => c.pinned).toList();
    final recent = filtered.where((c) => !c.pinned).toList();

    return Drawer(
      width: 320,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            // ── Header Brand Card ──────────────────────────────────────────
            Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [const Color(0xFF1B2135), const Color(0xFF141824)]
                      : [const Color(0xFFEEF2FF), const Color(0xFFF8FAFC)],
                ),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/icon.png',
                          width: 38,
                          height: 38,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Flexible(
                                  child: Text(
                                    AppConfig.appName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accent.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'v${AppConfig.appVersion}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Active: ${activePersona.name}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.secondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 19,
                        ),
                        tooltip: 'Toggle theme',
                        onPressed: widget.onThemeToggle,
                      ),
                      IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.settings_outlined, size: 19),
                        tooltip: 'Settings',
                        onPressed: () => _openRoute(const SettingsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Quick status pills
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _miniBadge(
                        icon: Icons.chat_bubble_outline,
                        label: '${widget.conversations.length} chats',
                        color: AppTheme.accent,
                      ),
                      _miniBadge(
                        icon: Icons.psychology_outlined,
                        label: '$_memoryCount memories',
                        color: AppTheme.accentTeal,
                      ),
                      _miniBadge(
                        icon: Icons.auto_awesome,
                        label: PollinationsService.configuredModel(),
                        color: const Color(0xFFEC4899),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Primary Actions + Search ───────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onNewChat();
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Chat'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  if (widget.onGenerateImage != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onGenerateImage!();
                      },
                      icon: const Icon(Icons.auto_awesome, size: 17),
                      label: const Text('Image'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Filter chats & messages…',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: cs.outlineVariant),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // ── Scrollable Body ────────────────────────────────────────────
            Expanded(
              child: ListView(
                key: const ValueKey('mybot_drawer_scroll'),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _sectionHeader('SPECIALIST AGENTS', '${personas.length}'),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 86,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: personas.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final p = personas[i];
                        final selected = p.id == widget.activePersonaId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.pop(context);
                            widget.onSelectPersona(p.id);
                          },
                          child: Container(
                            width: 78,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? p.color.withValues(alpha: 0.16)
                                  : cs.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected ? p.color : cs.outlineVariant,
                                width: selected ? 1.4 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: p.color,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    p.icon,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  p.name.split(' ').first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (pinned.isNotEmpty) ...[
                    _sectionHeader('PINNED CHATS', '${pinned.length}'),
                    const SizedBox(height: 4),
                    for (final c in pinned) _chatTile(c, cs),
                    const SizedBox(height: 8),
                  ],

                  _sectionHeader(
                    'RECENT CONVERSATIONS',
                    '${recent.length}',
                    actionLabel: 'All',
                    onAction: () => _openRoute(
                      HistoryScreen(conversations: widget.conversations),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (recent.isEmpty && pinned.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        _query.isEmpty
                            ? 'No conversations yet. Start a new chat!'
                            : 'No chats match "$_query".',
                        style: TextStyle(fontSize: 12, color: cs.secondary),
                      ),
                    )
                  else
                    for (final c in recent.take(12)) _chatTile(c, cs),

                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 6),
                  _sectionHeader('WORKSPACE & TOOLS', null),
                  const SizedBox(height: 4),
                  _toolTile(
                    icon: Icons.folder_outlined,
                    color: const Color(0xFFF59E0B),
                    title: 'Projects',
                    subtitle: 'Saved artifacts, images & files',
                    badge: '$_projectCount',
                    trailing: IconButton(
                      icon: const Icon(Icons.add_circle_outline, size: 19),
                      tooltip: 'Create project',
                      onPressed: _createProject,
                    ),
                    onTap: () => _openRoute(const ProjectsScreen()),
                  ),
                  _toolTile(
                    icon: Icons.smart_toy_outlined,
                    color: const Color(0xFF6366F1),
                    title: 'Automations & Plugins',
                    subtitle: 'Scheduled tasks & consent controls',
                    badge: '$_jobCount active',
                    onTap: () => _openRoute(const JobsScreen()),
                  ),
                  _toolTile(
                    icon: Icons.build_outlined,
                    color: const Color(0xFF14B8A6),
                    title: 'Skills & Workflows',
                    subtitle: 'Reusable slash-command prompts',
                    badge: '$_skillCount',
                    onTap: () => _openRoute(const SkillsScreen()),
                  ),
                  _toolTile(
                    icon: Icons.alarm_outlined,
                    color: const Color(0xFFEC4899),
                    title: 'Reminders',
                    subtitle: 'Scheduled alerts & nudges',
                    badge: '$_reminderCount due',
                    onTap: () => _openRoute(const RemindersScreen()),
                  ),
                  _toolTile(
                    icon: Icons.edit_note_outlined,
                    color: const Color(0xFF3B82F6),
                    title: 'Writing Canvas',
                    subtitle: 'Long-form drafts & edits',
                    onTap: () => _openRoute(const CanvasScreen()),
                  ),
                  _toolTile(
                    icon: Icons.terminal_outlined,
                    color: const Color(0xFF64748B),
                    title: 'Terminal',
                    subtitle: 'Command & diagnostics console',
                    onTap: () => _openRoute(const TerminalScreen()),
                  ),
                  _toolTile(
                    icon: Icons.history,
                    color: const Color(0xFF8B5CF6),
                    title: 'Full History & Search',
                    subtitle: 'Browse, pin, or clean past chats',
                    onTap: () => _openRoute(
                      HistoryScreen(conversations: widget.conversations),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),

            // ── Bottom Footer ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: cs.outlineVariant)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: AppTheme.accentTeal,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Local-first • Pollinations + Multi-AI',
                      style: TextStyle(fontSize: 11, color: cs.secondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      await StorageService.setUnlocked(false);
                      widget.onSignOut();
                    },
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Lock', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniBadge({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    String title,
    String? count, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: cs.secondary,
            ),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              count,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: cs.secondary,
              ),
            ),
          ),
        ],
        const Spacer(),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            child: Text(
              actionLabel,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.accent,
              ),
            ),
          ),
      ],
    );
  }

  Widget _chatTile(Conversation c, ColorScheme cs) {
    final p = personaById(c.personaId);
    final selected = c.id == widget.currentConversationId;
    final preview = c.messages.isNotEmpty
        ? c.messages.last.content.replaceAll('\n', ' ')
        : 'Empty conversation';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? AppTheme.accent.withValues(alpha: 0.1)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? BorderSide(color: AppTheme.accent.withValues(alpha: 0.35))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 2,
          ),
          leading: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: p.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(p.icon, color: p.color, size: 17),
          ),
          title: Row(
            children: [
              if (c.pinned)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.push_pin, size: 12, color: AppTheme.accent),
                ),
              Expanded(
                child: Text(
                  c.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                _relativeTime(c.updatedAt),
                style: TextStyle(fontSize: 10.5, color: cs.secondary),
              ),
            ],
          ),
          subtitle: Text(
            '${c.messages.length} msgs • $preview',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: cs.secondary),
          ),
          trailing: PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: Icon(Icons.more_vert, size: 17, color: cs.secondary),
            tooltip: 'Chat options',
            onSelected: (v) async {
              if (v == 'pin') {
                c.pinned = !c.pinned;
                await StorageService.saveConversation(c);
                widget.onDataChanged?.call();
                if (mounted) setState(() {});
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
                      c.pinned ? Icons.push_pin_outlined : Icons.push_pin,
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
          onTap: () {
            Navigator.pop(context);
            widget.onSelectConversation(c);
          },
        ),
      ),
    );
  }

  Widget _toolTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    String? badge,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: cs.secondary,
                ),
              ),
            ),
        ],
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 11, color: cs.secondary),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
