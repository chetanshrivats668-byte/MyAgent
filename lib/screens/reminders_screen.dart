import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../services/reminder_service.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  List<Map<String, dynamic>> _items = [];
  final _text = TextEditingController();
  final _when = TextEditingController(text: 'in 10m');
  DateTime? _pickedDateTime;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _when.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _items = await ReminderService.all();
    if (mounted) setState(() {});
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
    );
    if (time == null || !mounted) return;
    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _pickedDateTime = combined;
      _when.text =
          '${date.day}/${date.month} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _schedule() async {
    final body = _text.text.trim();
    if (body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter reminder text.')),
      );
      return;
    }
    final at = _pickedDateTime ?? ReminderService.parseWhen('${_when.text} $body');
    if (at == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not parse time. Try "in 10m", "at 21:30", or pick a date/time.'),
        ),
      );
      return;
    }
    await ReminderService.schedule(text: body, at: at);
    _text.clear();
    _pickedDateTime = null;
    await _load();
  }

  String _formatAt(String iso, bool done) {
    final at = DateTime.tryParse(iso);
    if (at == null) return iso;
    final now = DateTime.now();
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    final dayLabel =
        at.year == now.year && at.month == now.month && at.day == now.day
        ? 'Today'
        : (at.year == now.year &&
                  at.month == now.month &&
                  at.day == now.day + 1
              ? 'Tomorrow'
              : '${at.day}/${at.month}');
    if (done) return 'Completed • $dayLabel, $hh:$mm';
    final diff = at.difference(now);
    if (diff.isNegative) {
      final mins = diff.inMinutes.abs();
      return 'Overdue (${mins}m ago) • $dayLabel, $hh:$mm';
    }
    if (diff.inMinutes < 60) {
      return 'In ${diff.inMinutes}m • $dayLabel, $hh:$mm';
    }
    if (diff.inHours < 24) {
      return 'In ${diff.inHours}h • $dayLabel, $hh:$mm';
    }
    return '$dayLabel, $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final upcomingCount = _items.where((e) {
      if (e['done'] == true) return false;
      final at = DateTime.tryParse(e['at'].toString());
      return at == null || at.isAfter(now);
    }).length;
    final overdueCount = _items.where((e) {
      if (e['done'] == true) return false;
      final at = DateTime.tryParse(e['at'].toString());
      return at != null && !at.isAfter(now);
    }).length;
    final doneCount = _items.where((e) => e['done'] == true).length;

    final filtered = _items.where((e) {
      final done = e['done'] == true;
      if (_filter == 'upcoming') return !done;
      if (_filter == 'done') return done;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Reminders',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (doneCount > 0)
            IconButton(
              icon: const Icon(Icons.cleaning_services_outlined),
              tooltip: 'Clear completed',
              onPressed: () async {
                await ReminderService.clearCompleted();
                await _load();
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [
          // ── Summary Row ──────────────────────────────────────────────────
          Row(
            children: [
              _stat('Upcoming', '$upcomingCount', AppTheme.accent),
              const SizedBox(width: 8),
              _stat('Overdue', '$overdueCount', Colors.orange),
              const SizedBox(width: 8),
              _stat('Completed', '$doneCount', AppTheme.accentTeal),
            ],
          ),
          const SizedBox(height: 12),

          // ── Quick Create Card ────────────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.add_alarm, size: 18, color: AppTheme.accent),
                      SizedBox(width: 8),
                      Text(
                        'Schedule Reminder',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _text,
                    decoration: const InputDecoration(
                      labelText: 'What should I remind you about?',
                      hintText: 'e.g. Call mom, Review PR, Drink water',
                    ),
                    onSubmitted: (_) => _schedule(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _when,
                          onChanged: (_) => _pickedDateTime = null,
                          decoration: const InputDecoration(
                            labelText: 'When (in 10m / at 21:30)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _pickDateTime,
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: const Text('Pick'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final q in const ['in 10m', 'in 30m', 'in 1h', 'at 21:00'])
                        ActionChip(
                          label: Text(q, style: const TextStyle(fontSize: 12)),
                          onPressed: () => setState(() {
                            _pickedDateTime = null;
                            _when.text = q;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _schedule,
                    icon: const Icon(Icons.alarm_add, size: 18),
                    label: const Text('Schedule Reminder'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Filter Chips ─────────────────────────────────────────────────
          Row(
            children: [
              ChoiceChip(
                label: Text(
                  'All (${_items.length})',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _filter == 'all',
                onSelected: (_) => setState(() => _filter = 'all'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(
                  'Upcoming (${upcomingCount + overdueCount})',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _filter == 'upcoming',
                onSelected: (_) => setState(() => _filter = 'upcoming'),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: Text(
                  'Done ($doneCount)',
                  style: const TextStyle(fontSize: 12),
                ),
                selected: _filter == 'done',
                onSelected: (_) => setState(() => _filter = 'done'),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (filtered.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.alarm_off, size: 34, color: cs.secondary),
                    const SizedBox(height: 8),
                    Text(
                      _items.isEmpty
                          ? 'No reminders scheduled yet.'
                          : 'No reminders in this filter.',
                      style: TextStyle(color: cs.secondary),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final r in filtered) _reminderCard(r, cs),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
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

  Widget _reminderCard(Map<String, dynamic> r, ColorScheme cs) {
    final id = r['id'].toString();
    final text = (r['text'] ?? '').toString();
    final atIso = (r['at'] ?? '').toString();
    final done = r['done'] == true;
    final at = DateTime.tryParse(atIso);
    final overdue = !done && at != null && !at.isAfter(DateTime.now());
    final accent = done
        ? AppTheme.accentTeal
        : (overdue ? Colors.orange : AppTheme.accent);

    return Dismissible(
      key: ValueKey('rem_$id'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: Colors.redAccent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) async {
        await ReminderService.delete(id);
        await _load();
      },
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: IconButton(
            icon: Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: accent,
            ),
            tooltip: done ? 'Mark pending' : 'Mark done',
            onPressed: () async {
              await ReminderService.toggleDone(id, !done);
              await _load();
            },
          ),
          title: Text(
            text,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: done ? TextDecoration.lineThrough : null,
              color: done ? cs.secondary : null,
            ),
          ),
          subtitle: Text(
            _formatAt(atIso, done),
            style: TextStyle(
              fontSize: 12,
              color: overdue ? Colors.orange.shade800 : cs.secondary,
            ),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline, size: 19),
            tooltip: 'Delete reminder',
            onPressed: () async {
              await ReminderService.delete(id);
              await _load();
            },
          ),
        ),
      ),
    );
  }
}
