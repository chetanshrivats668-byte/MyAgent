import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/app_theme.dart';
import '../services/job_service.dart';
import '../services/notify_service.dart';
import '../services/plugin_service.dart';

/// Automations Studio: scheduled plugin jobs, per-plugin consent, and run logs.
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  List<AutomationJob> _jobs = [];
  List<String> _logs = [];
  String _pluginQuery = '';
  String _logFilter = 'all';
  String? _runningJobId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _jobs = await JobService.all();
    _logs = await JobService.recentLogs();
    if (mounted) setState(() {});
  }

  Future<void> _openCreateSheet({
    String? initialPluginId,
    String? initialName,
    String? initialArgs,
    String? initialWhen,
  }) async {
    final plugins = PluginService.all();
    var pluginId = initialPluginId ?? plugins.first.id;
    final nameCtrl = TextEditingController(text: initialName ?? '');
    final argsCtrl = TextEditingController(text: initialArgs ?? '');
    final whenCtrl = TextEditingController(text: initialWhen ?? 'daily 09:00');
    String? errorMsg;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final plugin = PluginService.byId(pluginId) ?? plugins.first;
          final cs = Theme.of(ctx).colorScheme;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              18,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.smart_toy_outlined, color: AppTheme.accent),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'New Automation Job',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx, false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: pluginId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Plugin'),
                    items: [
                      for (final p in plugins)
                        DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.title} (${p.id})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setSheet(() {
                        pluginId = v;
                        errorMsg = null;
                      });
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${plugin.description} • Format: ${plugin.usage}',
                    style: TextStyle(fontSize: 11.5, color: cs.secondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Job name (optional)',
                      hintText: plugin.title,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: argsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Arguments (key=value)',
                      hintText: 'to=a@b.com subject=Hi body="Hello there"',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: whenCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Schedule',
                      hintText: 'in 10m | at 21:30 | daily 09:00 | every 30m',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in const [
                        'in 10m',
                        'every 30m',
                        'every 2h',
                        'daily 09:00',
                      ])
                        ActionChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          onPressed: () => setSheet(() {
                            whenCtrl.text = s;
                            errorMsg = null;
                          }),
                        ),
                    ],
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () async {
                      final sched = JobService.parseSchedule(whenCtrl.text);
                      if (sched == null) {
                        setSheet(
                          () => errorMsg =
                              'Invalid schedule. Use: in 10m, at 21:30, daily 09:00, or every 30m.',
                        );
                        return;
                      }
                      final args = <String, String>{};
                      for (final m in RegExp(
                        r'(\w+)=("[^"]*"|\S+)',
                      ).allMatches(argsCtrl.text)) {
                        var v = m.group(2)!;
                        if (v.startsWith('"') && v.endsWith('"')) {
                          v = v.substring(1, v.length - 1);
                        }
                        args[m.group(1)!] = v;
                      }
                      await JobService.create(
                        name: nameCtrl.text.trim().isEmpty
                            ? plugin.title
                            : nameCtrl.text.trim(),
                        pluginId: plugin.id,
                        args: args,
                        schedule: sched[0],
                        at: sched[1],
                      );
                      await NotifyService.ensurePermission();
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    },
                    icon: const Icon(Icons.schedule),
                    label: const Text('Schedule Automation'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    nameCtrl.dispose();
    argsCtrl.dispose();
    whenCtrl.dispose();
    if (created == true) {
      await _load();
    }
  }

  Future<void> _deleteJob(AutomationJob j) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete automation?'),
        content: Text('Delete "${j.name}" (${j.pluginId})?'),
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
      await JobService.delete(j.id);
      await _load();
    }
  }

  String _formatSchedule(AutomationJob j) {
    if (j.schedule == 'interval') return 'Every ${j.at}m';
    final dt = DateTime.tryParse(j.at);
    if (dt == null) return j.schedule;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (j.schedule == 'daily') return 'Daily at $hh:$mm';
    return 'Once at $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final plugins = PluginService.all();
    final activeJobs = _jobs.where((j) => j.enabled).length;
    final consentWait = _jobs.where((j) {
      final p = PluginService.byId(j.pluginId);
      return j.enabled && p != null && !PluginService.autoEnabled(p);
    }).length;
    final filteredPlugins = plugins.where((p) {
      if (_pluginQuery.trim().isEmpty) return true;
      final q = _pluginQuery.trim().toLowerCase();
      return p.id.toLowerCase().contains(q) ||
          p.title.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q);
    }).toList();
    final filteredLogs = _logs.where((l) {
      if (_logFilter == 'ok') return l.contains(' ok:');
      if (_logFilter == 'fail') return l.contains(' fail:');
      return true;
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Automations',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: _load,
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Jobs (${_jobs.length})'),
              Tab(text: 'Plugins (${plugins.length})'),
              Tab(text: 'Logs (${_logs.length})'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openCreateSheet(),
          icon: const Icon(Icons.add),
          label: const Text('New Job'),
        ),
        body: TabBarView(
          children: [
            // ── Jobs Tab ───────────────────────────────────────────────────
            RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
                children: [
                  Row(
                    children: [
                      _statCard('Total', '${_jobs.length}', AppTheme.accent),
                      const SizedBox(width: 8),
                      _statCard('Active', '$activeJobs', AppTheme.accentTeal),
                      const SizedBox(width: 8),
                      _statCard(
                        'Consent Off',
                        '$consentWait',
                        const Color(0xFFF59E0B),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'QUICK TEMPLATES',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: cs.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _templateChip(
                          'Daily Tech News',
                          Icons.newspaper,
                          () => _openCreateSheet(
                            initialPluginId: 'web_search',
                            initialName: 'Daily Tech News',
                            initialArgs: 'query="AI technology news today"',
                            initialWhen: 'daily 09:00',
                          ),
                        ),
                        const SizedBox(width: 8),
                        _templateChip(
                          'Battery Check',
                          Icons.battery_std,
                          () => _openCreateSheet(
                            initialPluginId: 'battery',
                            initialName: 'Hourly Battery Check',
                            initialWhen: 'every 60m',
                          ),
                        ),
                        const SizedBox(width: 8),
                        _templateChip(
                          'Daily Reminder',
                          Icons.notifications_active_outlined,
                          () => _openCreateSheet(
                            initialPluginId: 'notify',
                            initialName: 'Standup Nudge',
                            initialArgs: 'title=Standup body="Time for standup"',
                            initialWhen: 'daily 09:30',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_jobs.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.smart_toy_outlined,
                              size: 38,
                              color: cs.secondary,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No scheduled automations yet',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tap "New Job" or pick a template above to automate plugins on a schedule.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final j in _jobs) _jobCard(j, cs),
                ],
              ),
            ),

            // ── Plugins Tab ────────────────────────────────────────────────
            ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _pluginQuery = v),
                  decoration: const InputDecoration(
                    hintText: 'Search plugins…',
                    prefixIcon: Icon(Icons.search, size: 19),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.security_outlined,
                        size: 18,
                        color: AppTheme.accent,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Auto-run ON allows tools and scheduled jobs to execute without prompting. Side-effect plugins default OFF.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final p in filteredPlugins) _pluginCard(p, cs),
              ],
            ),

            // ── Logs Tab ───────────────────────────────────────────────────
            ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All', style: TextStyle(fontSize: 12)),
                      selected: _logFilter == 'all',
                      onSelected: (_) => setState(() => _logFilter = 'all'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text(
                        'Success',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _logFilter == 'ok',
                      onSelected: (_) => setState(() => _logFilter = 'ok'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text(
                        'Failed',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _logFilter == 'fail',
                      onSelected: (_) => setState(() => _logFilter = 'fail'),
                    ),
                    const Spacer(),
                    if (_logs.isNotEmpty)
                      TextButton.icon(
                        onPressed: () async {
                          await JobService.clearLogs();
                          await _load();
                        },
                        icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                        label: const Text('Clear'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (filteredLogs.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'No matching run logs yet.',
                          style: TextStyle(color: cs.secondary),
                        ),
                      ),
                    ),
                  )
                else
                  for (final l in filteredLogs)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              l.contains(' fail:')
                                  ? Icons.error_outline
                                  : Icons.check_circle_outline,
                              size: 18,
                              color: l.contains(' fail:')
                                  ? Colors.redAccent
                                  : AppTheme.accentTeal,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SelectableText(
                                l,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11.5,
                                  height: 1.4,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy, size: 16),
                              tooltip: 'Copy log',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: l));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Log copied')),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String label, String value, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _templateChip(String label, IconData icon, VoidCallback onTap) {
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
    );
  }

  Widget _jobCard(AutomationJob j, ColorScheme cs) {
    final running = _runningJobId == j.id;
    final hasError = j.lastStatus.startsWith('❌');
    final waiting = j.lastStatus.startsWith('⏸️');
    final statusColor = hasError
        ? Colors.redAccent
        : (waiting ? Colors.orange : AppTheme.accentTeal);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.bolt,
                    color: AppTheme.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        j.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${j.pluginId} • ${_formatSchedule(j)}',
                        style: TextStyle(fontSize: 12, color: cs.secondary),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: j.enabled,
                  onChanged: (v) async {
                    await JobService.save(j.copyWith(enabled: v));
                    await _load();
                  },
                ),
              ],
            ),
            if (j.args.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  j.args.entries.map((e) => '${e.key}=${e.value}').join('  '),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: cs.secondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      j.lastStatus.isEmpty ? 'Ready to run' : j.lastStatus,
                      style: TextStyle(fontSize: 11.5, color: statusColor),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  tooltip: 'Run now',
                  onPressed: running
                      ? null
                      : () async {
                          setState(() => _runningJobId = j.id);
                          await JobService.runOne(j);
                          if (mounted) {
                            setState(() => _runningJobId = null);
                            await _load();
                          }
                        },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete job',
                  onPressed: () => _deleteJob(j),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pluginCard(ToolPlugin p, ColorScheme cs) {
    final auto = PluginService.autoEnabled(p);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (auto ? AppTheme.accentTeal : Colors.orange)
                                      .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              auto ? 'AUTO' : 'ASK',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: auto
                                    ? AppTheme.accentTeal
                                    : Colors.orange.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.description,
                        style: TextStyle(fontSize: 12, color: cs.secondary),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: auto,
                  onChanged: (v) async {
                    await PluginService.setAuto(p.id, v);
                    setState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              p.usage,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: cs.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
