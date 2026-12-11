import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/device_action_service.dart';

/// Safe in-app terminal (feature #60, terminal part).
/// Runs sandboxed commands only — the app never executes system processes.
/// Browser workflows use external browser via url_launcher.
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});
  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final _ctrl = TextEditingController();
  final _lines = <String>[
    'mybot terminal (sandboxed). Type "help".',
    'System commands are blocked by design — try: echo, date, calc, open, clear.',
  ];

  void _exec() {
    final raw = _ctrl.text.trim();
    _ctrl.clear();
    if (raw.isEmpty) return;
    setState(() => _lines.add('\$ $raw'));
    final low = raw.toLowerCase();
    if (low == 'help') {
      setState(
        () => _lines.addAll([
          'Commands:',
          '  echo <text> — print text',
          '  date — current date/time',
          '  calc <expr> — e.g. calc 2+3*4',
          '  open <url> — open in browser (approval-free viewer)',
          '  clear — clear screen',
        ]),
      );
      return;
    }
    if (low == 'clear') {
      setState(() => _lines.clear());
      return;
    }
    if (low.startsWith('echo ')) {
      setState(() => _lines.add(raw.substring(5)));
      return;
    }
    if (low == 'date') {
      setState(() => _lines.add(DateTime.now().toString()));
      return;
    }
    if (low.startsWith('calc ')) {
      final expr = raw.substring(5).trim();
      try {
        final v = _calc(expr);
        setState(() => _lines.add('= $v'));
      } catch (e) {
        setState(() => _lines.add('calc error: $e'));
      }
      return;
    }
    if (low.startsWith('open ')) {
      final url = raw.substring(5).trim();
      DeviceActionService.openBrowser(url).then((err) {
        if (mounted) {
          setState(() => _lines.add(err ?? 'Opened $url in browser.'));
        }
      });
      return;
    }
    setState(
      () => _lines.add(
        'Blocked: only sandboxed commands allowed (no system shell). Type "help".',
      ),
    );
  }

  double _calc(String expr) {
    // Tiny safe evaluator: numbers + - * / ( ) and decimals.
    final s = expr.replaceAll(' ', '');
    if (!RegExp(r'^[0-9+\-*/().]+$').hasMatch(s)) {
      throw 'only 0-9 + - * / ( ) allowed';
    }
    final tokens = <String>[];
    var buf = '';
    for (final ch in s.split('')) {
      if ('0123456789.'.contains(ch)) {
        buf += ch;
      } else {
        if (buf.isNotEmpty) {
          tokens.add(buf);
          buf = '';
        }
        tokens.add(ch);
      }
    }
    if (buf.isNotEmpty) tokens.add(buf);
    // Shunting-yard.
    final out = <String>[];
    final ops = <String>[];
    int prec(String o) => o == '+' || o == '-' ? 1 : 2;
    for (final t in tokens) {
      if (double.tryParse(t) != null) {
        out.add(t);
      } else if ('+-*/'.contains(t)) {
        while (ops.isNotEmpty && ops.last != '(' && prec(ops.last) >= prec(t)) {
          out.add(ops.removeLast());
        }
        ops.add(t);
      } else if (t == '(') {
        ops.add(t);
      } else if (t == ')') {
        while (ops.isNotEmpty && ops.last != '(') {
          out.add(ops.removeLast());
        }
        if (ops.isEmpty) throw 'mismatched ()';
        ops.removeLast();
      }
    }
    while (ops.isNotEmpty) {
      final o = ops.removeLast();
      if (o == '(') throw 'mismatched ()';
      out.add(o);
    }
    final st = <double>[];
    for (final t in out) {
      final n = double.tryParse(t);
      if (n != null) {
        st.add(n);
      } else {
        if (st.length < 2) throw 'bad expression';
        final b = st.removeLast();
        final a = st.removeLast();
        st.add(
          t == '+'
              ? a + b
              : t == '-'
              ? a - b
              : t == '*'
              ? a * b
              : b == 0
              ? throw 'divide by zero'
              : a / b,
        );
      }
    }
    if (st.length != 1) throw 'bad expression';
    return st.single;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terminal (sandboxed)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _lines.join('\n')));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Copied')));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              color: Colors.black,
              padding: const EdgeInsets.all(12),
              child: ListView(
                children: [
                  for (final l in _lines)
                    SelectableText(
                      l,
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      hintText: 'Type command…',
                    ),
                    onSubmitted: (_) => _exec(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: _exec,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
