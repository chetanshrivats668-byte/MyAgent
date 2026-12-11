import 'package:flutter/material.dart';
import '../config/api_config.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../models/agent_persona.dart';
import '../services/memory_service.dart';
import '../services/nvidia_service.dart';
import '../services/pollinations_service.dart';
import '../services/storage_service.dart';
import '../services/voice_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _persona;
  late bool _autoSearch;
  late String _provider;
  late String _searxng;
  late String _model;
  late String _gatewayKey;
  late String _style;
  late bool _voice;
  late String _theme;
  late String _effort;
  late double _creativity;
  late String _custom;
  late String _target;
  late bool _handsFree;
  late bool _autoSpeak;
  late String _ttsLang;
  late double _ttsRate;
  late double _ttsPitch;
  late String _ttsVoice;
  late String _gmailUser;
  late String _gmailPass;
  late String _pollinationsModel;
  late String _pollinationsSize;
  late bool _pollinationsEnhance;
  late String _pollinationsKey;
  late String _tavilyKey;
  late String _groqWhisperKey;

  bool _obscureGateway = true;
  bool _obscurePollinations = true;
  bool _obscureTavily = true;
  bool _obscureGroq = true;
  bool _obscureGmail = true;
  bool _testingBackend = false;
  BackendDiagnosticResult? _diag;
  String _category = 'all';

  List<Map<String, String>> _voices = [];
  late Future<List<String>> _memFuture;

  @override
  void initState() {
    super.initState();
    _persona = StorageService.setting('defaultPersona', 'study');
    _autoSearch = StorageService.setting('autoSearch', true);
    _provider = StorageService.setting('provider', 'DuckDuckGo');
    _searxng = StorageService.setting(
      'searxngInstance',
      defaultSearxngInstance,
    );
    _model = StorageService.setting('nvidiaModel', '');
    if (_model.isNotEmpty && !backendChatModels.contains(_model)) {
      _model = '';
    }
    _gatewayKey = StorageService.setting('gatewayApiKey', '');
    _style = StorageService.setting('responseStyle', 'balanced');
    _voice = StorageService.setting('voiceEnabled', true);
    _theme = StorageService.setting('themeMode', 'light');
    _effort = StorageService.setting('reasoningEffort', 'medium');
    _creativity = StorageService.setting('creativity', 0.7);
    _custom = StorageService.setting('customInstructions', '');
    _target = StorageService.setting('translateTarget', 'English');
    _handsFree = StorageService.setting('handsFree', false);
    _autoSpeak = StorageService.setting('autoSpeak', false);
    _ttsLang = StorageService.setting('ttsLanguage', 'en-US');
    _ttsRate = StorageService.setting('ttsRate', 0.5);
    _ttsPitch = StorageService.setting('ttsPitch', 1.0);
    _ttsVoice = StorageService.setting('ttsVoice', '');
    _gmailUser = StorageService.setting('gmailUser', '');
    _gmailPass = StorageService.setting('gmailAppPassword', '');
    _pollinationsModel = StorageService.setting(
      'pollinationsModel',
      pollinationsDefaultModel,
    );
    _pollinationsSize = StorageService.setting(
      'pollinationsSize',
      pollinationsDefaultSize,
    );
    _pollinationsEnhance = StorageService.setting('pollinationsEnhance', false);
    _pollinationsKey = StorageService.setting('pollinationsApiKey', '');
    _tavilyKey = StorageService.setting('tavilyApiKey', '');
    _groqWhisperKey = StorageService.setting('groqWhisperKey', '');
    _memFuture = MemoryService.facts();
    _loadVoices();
  }

  Future<void> _loadVoices() async {
    try {
      _voices = await VoiceService().voices();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _refreshMemory() {
    _memFuture = MemoryService.facts();
    setState(() {});
  }

  Future<void> _testBackend() async {
    final cleanKey = NvidiaService.normalizeGatewayKey(_gatewayKey);
    await StorageService.setSetting('gatewayApiKey', cleanKey);
    setState(() {
      _gatewayKey = cleanKey;
      _testingBackend = true;
      _diag = null;
    });
    final res = await NvidiaService().testConnection(testKey: cleanKey);
    if (!mounted) return;
    setState(() {
      _testingBackend = false;
      _diag = res;
    });
  }

  Future<void> _save() async {
    await StorageService.setSetting('defaultPersona', _persona);
    await StorageService.setSetting('autoSearch', _autoSearch);
    await StorageService.setSetting('provider', _provider);
    await StorageService.setSetting('searxngInstance', _searxng);
    await StorageService.setSetting('nvidiaModel', _model);
    await StorageService.setSetting(
      'gatewayApiKey',
      NvidiaService.normalizeGatewayKey(_gatewayKey),
    );
    await StorageService.setSetting('responseStyle', _style);
    await StorageService.setSetting('voiceEnabled', _voice);
    await StorageService.setSetting('themeMode', _theme);
    await StorageService.setSetting('reasoningEffort', _effort);
    await StorageService.setSetting('creativity', _creativity);
    await StorageService.setSetting('customInstructions', _custom);
    await StorageService.setSetting('translateTarget', _target);
    await StorageService.setSetting('handsFree', _handsFree);
    await StorageService.setSetting('autoSpeak', _autoSpeak);
    await StorageService.setSetting('ttsLanguage', _ttsLang);
    await StorageService.setSetting('ttsRate', _ttsRate);
    await StorageService.setSetting('ttsPitch', _ttsPitch);
    await StorageService.setSetting('ttsVoice', _ttsVoice);
    await StorageService.setSetting('gmailUser', _gmailUser);
    await StorageService.setSetting('gmailAppPassword', _gmailPass);
    await StorageService.setSetting('pollinationsModel', _pollinationsModel);
    await StorageService.setSetting('pollinationsSize', _pollinationsSize);
    await StorageService.setSetting(
      'pollinationsEnhance',
      _pollinationsEnhance,
    );
    await StorageService.setSetting(
      'pollinationsApiKey',
      _pollinationsKey.trim(),
    );
    await StorageService.setSetting('tavilyApiKey', _tavilyKey.trim());
    await StorageService.setSetting('groqWhisperKey', _groqWhisperKey.trim());
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Settings saved')));
    }
  }

  bool _showCat(String id) => _category == 'all' || _category == id;

  Widget _section(
    String title,
    IconData icon,
    Color color,
    List<Widget> children, {
    String? subtitle,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 11.5, color: cs.secondary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _dropdown(
    String label,
    String value,
    List<MapEntry<String, String>> options,
    ValueChanged<String?> onChanged,
  ) {
    final valid = options.any((e) => e.key == value)
        ? value
        : options.first.key;
    return DropdownButtonFormField<String>(
      initialValue: valid,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      selectedItemBuilder: (_) => [
        for (final e in options) Text(e.value, overflow: TextOverflow.ellipsis),
      ],
      items: [
        for (final e in options)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }

  Widget _choiceRow(
    String label,
    String selected,
    List<MapEntry<String, String>> options,
    ValueChanged<String> onSelected,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: cs.secondary,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o.value, style: const TextStyle(fontSize: 12)),
                selected: selected == o.key,
                onSelected: (_) => onSelected(o.key),
              ),
          ],
        ),
      ],
    );
  }

  Widget _sliderTile(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                value.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent,
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _switch(
    String title,
    String? subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      title: Text(title, style: const TextStyle(fontSize: 14)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 12)),
      value: value,
      contentPadding: EdgeInsets.zero,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasKey = _gatewayKey.trim().isNotEmpty;
    const categories = [
      MapEntry('all', 'All'),
      MapEntry('backend', 'AI & Backend'),
      MapEntry('images', 'Images'),
      MapEntry('persona', 'Persona'),
      MapEntry('voice', 'Voice'),
      MapEntry('search', 'Search & Memory'),
      MapEntry('mail', 'Mail & Data'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Save'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: cs.surface,
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          child: FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save All Settings'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          // ── Status Summary Card ──────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppTheme.accent.withValues(alpha: 0.14),
                  AppTheme.accentTeal.withValues(alpha: 0.10),
                ],
              ),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.cloud_outlined,
                      size: 18,
                      color: AppTheme.accent,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Render AI Gateway',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (hasKey ? Colors.green : Colors.orange)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        hasKey ? 'Key Configured' : 'No Key Set',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: hasKey
                              ? Colors.green.shade700
                              : Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$nvidiaBackendBaseUrl • ${backendChatModels.length} chat models • ${imageUnderstandingModels.length} vision models',
                  style: TextStyle(fontSize: 11.5, color: cs.secondary),
                ),
              ],
            ),
          ),

          // ── Category Filter Bar ──────────────────────────────────────────
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final c = categories[i];
                return ChoiceChip(
                  label: Text(c.value, style: const TextStyle(fontSize: 12)),
                  selected: _category == c.key,
                  onSelected: (_) => setState(() => _category = c.key),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          if (_showCat('backend'))
            _section(
              'Models & Backend Gateway',
              Icons.memory,
              AppTheme.accent,
              [
                _dropdown(
                  'Default chat model',
                  _model,
                  [
                    const MapEntry('', 'Auto (Per persona)'),
                    for (final m in backendChatModels)
                      MapEntry(m, backendChatModelLabels[m] ?? m),
                  ],
                  (v) => setState(() => _model = v ?? ''),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _gatewayKey,
                  obscureText: _obscureGateway,
                  decoration: InputDecoration(
                    labelText: 'Gateway API key',
                    hintText: 'Paste your Render gateway API key',
                    helperText: _gatewayKey.trim().isEmpty
                        ? 'Required by Render backend (empty key returns HTTP 401). Auto-saves as you type.'
                        : 'Saved on device. Tap Test Backend below to verify.',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureGateway
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _obscureGateway = !_obscureGateway),
                    ),
                  ),
                  onChanged: (v) {
                    final clean = NvidiaService.normalizeGatewayKey(v);
                    setState(() => _gatewayKey = clean);
                    StorageService.setSetting('gatewayApiKey', clean);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _testingBackend ? null : _testBackend,
                      icon: _testingBackend
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.network_check, size: 18),
                      label: Text(
                        _testingBackend ? 'Testing…' : 'Test Backend',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Vision: ${imageUnderstandingModels.map((m) => m.split('/').last).join(', ')}',
                        style: TextStyle(fontSize: 11, color: cs.secondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (_diag != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (_diag!.ok ? Colors.green : Colors.redAccent)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (_diag!.ok ? Colors.green : Colors.redAccent)
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _diag!.ok
                              ? Icons.check_circle_outline
                              : Icons.error_outline,
                          size: 18,
                          color: _diag!.ok ? Colors.green : Colors.redAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _diag!.summary,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              subtitle: '5 chat models • automatic image-understanding routing',
            ),

          if (_showCat('images'))
            _section(
              'Image Generation (Pollinations AI)',
              Icons.auto_awesome,
              const Color(0xFFEC4899),
              [
                _dropdown(
                  'Pollinations model',
                  _pollinationsModel,
                  PollinationsService.availableModels.entries.toList(),
                  (v) => setState(
                    () => _pollinationsModel = v ?? pollinationsDefaultModel,
                  ),
                ),
                const SizedBox(height: 10),
                _dropdown(
                  'Default image size',
                  _pollinationsSize,
                  PollinationsService.availableSizes.entries.toList(),
                  (v) => setState(
                    () => _pollinationsSize = v ?? pollinationsDefaultSize,
                  ),
                ),
                const SizedBox(height: 4),
                _switch(
                  'Enhance prompts automatically',
                  'Lets Pollinations refine short prompts for richer detail',
                  _pollinationsEnhance,
                  (v) => setState(() => _pollinationsEnhance = v),
                ),
                const SizedBox(height: 4),
                TextFormField(
                  initialValue: _pollinationsKey,
                  obscureText: _obscurePollinations,
                  decoration: InputDecoration(
                    labelText: 'Pollinations API key (optional)',
                    hintText: 'Leave blank for free public generation',
                    helperText:
                        'Optional key from enter.pollinations.ai to bypass the 45s IP cooldown.',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePollinations
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => setState(
                        () => _obscurePollinations = !_obscurePollinations,
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    _pollinationsKey = v.trim();
                    StorageService.setSetting(
                      'pollinationsApiKey',
                      _pollinationsKey,
                    );
                  },
                ),
              ],
              subtitle: 'Free image.pollinations.ai or gen.pollinations.ai',
            ),

          if (_showCat('persona'))
            _section(
              'Personalization & Appearance',
              Icons.tune,
              const Color(0xFF8B5CF6),
              [
                _dropdown(
                  'Default persona',
                  _persona,
                  [for (final p in personas) MapEntry(p.id, p.name)],
                  (v) => setState(() => _persona = v ?? 'study'),
                ),
                const SizedBox(height: 12),
                _choiceRow(
                  'Response style',
                  _style,
                  const [
                    MapEntry('concise', 'Concise'),
                    MapEntry('balanced', 'Balanced'),
                    MapEntry('detailed', 'Detailed'),
                    MapEntry('funny', 'Witty'),
                  ],
                  (v) => setState(() => _style = v),
                ),
                const SizedBox(height: 12),
                _choiceRow(
                  'Reasoning effort',
                  _effort,
                  const [
                    MapEntry('low', 'Low (Fast)'),
                    MapEntry('medium', 'Medium'),
                    MapEntry('high', 'High (Step-by-step)'),
                  ],
                  (v) => setState(() => _effort = v),
                ),
                const SizedBox(height: 12),
                _sliderTile(
                  'Creativity (temperature)',
                  _creativity,
                  0.0,
                  1.5,
                  (v) => setState(() => _creativity = v),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  initialValue: _custom,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Custom instructions',
                    hintText: 'e.g. Class 10 student. Prefer concise examples.',
                  ),
                  onChanged: (v) => _custom = v,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _target,
                  decoration: const InputDecoration(
                    labelText: 'Default translation target',
                  ),
                  onChanged: (v) => _target = v,
                ),
                const SizedBox(height: 12),
                _choiceRow(
                  'App theme',
                  _theme,
                  const [
                    MapEntry('light', 'Light'),
                    MapEntry('dark', 'Dark'),
                    MapEntry('system', 'System'),
                  ],
                  (v) => setState(() => _theme = v),
                ),
              ],
              subtitle: 'Persona, tone, reasoning depth, and theme',
            ),

          if (_showCat('voice'))
            _section(
              'Voice & Hands-Free',
              Icons.record_voice_over,
              AppTheme.accentTeal,
              [
                _switch(
                  'Voice input / read-aloud',
                  null,
                  _voice,
                  (v) => setState(() => _voice = v),
                ),
                _switch(
                  'Auto-speak replies',
                  'Read every assistant reply aloud automatically',
                  _autoSpeak,
                  (v) => setState(() => _autoSpeak = v),
                ),
                _switch(
                  'Hands-free chat',
                  'Mic auto-sends and listens continuously',
                  _handsFree,
                  (v) => setState(() => _handsFree = v),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  initialValue: _ttsLang,
                  decoration: const InputDecoration(
                    labelText: 'Voice language',
                    hintText: 'en-US, hi-IN…',
                  ),
                  onChanged: (v) => _ttsLang = v,
                ),
                const SizedBox(height: 8),
                _sliderTile(
                  'Speech rate',
                  _ttsRate,
                  0.1,
                  1.0,
                  (v) => setState(() => _ttsRate = v),
                ),
                _sliderTile(
                  'Speech pitch',
                  _ttsPitch,
                  0.5,
                  2.0,
                  (v) => setState(() => _ttsPitch = v),
                ),
                if (_voices.isNotEmpty)
                  _dropdown('System voice', _ttsVoice, [
                    const MapEntry('', 'System default'),
                    for (final v in _voices)
                      MapEntry(v['name']!, '${v['name']} (${v['locale']})'),
                  ], (v) => setState(() => _ttsVoice = v ?? '')),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _groqWhisperKey,
                  obscureText: _obscureGroq,
                  decoration: InputDecoration(
                    labelText: 'Groq Whisper API key (optional audio files)',
                    hintText: 'gsk_… for /audio transcription',
                    helperText:
                        'Required only for audio file transcription; on-device mic uses system speech recognition.',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureGroq ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _obscureGroq = !_obscureGroq),
                    ),
                  ),
                  onChanged: (v) {
                    _groqWhisperKey = v.trim();
                    StorageService.setSetting(
                      'groqWhisperKey',
                      _groqWhisperKey,
                    );
                  },
                ),
              ],
              subtitle: 'On-device STT, TTS & optional Whisper transcription',
            ),

          if (_showCat('search')) ...[
            _section(
              'Web Search',
              Icons.travel_explore,
              const Color(0xFF3B82F6),
              [
                _switch(
                  'Automatic web search',
                  'Search live web results when freshness matters',
                  _autoSearch,
                  (v) => setState(() => _autoSearch = v),
                ),
                const SizedBox(height: 6),
                _dropdown(
                  'Search provider',
                  _provider,
                  const [
                    MapEntry('DuckDuckGo', 'DuckDuckGo (default)'),
                    MapEntry('Tavily', 'Tavily (if key set)'),
                    MapEntry('SearXNG', 'SearXNG (custom)'),
                  ],
                  (v) => setState(() => _provider = v ?? 'DuckDuckGo'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _searxng,
                  decoration: const InputDecoration(
                    labelText: 'SearXNG instance URL',
                  ),
                  onChanged: (v) => _searxng = v,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _tavilyKey,
                  obscureText: _obscureTavily,
                  decoration: InputDecoration(
                    labelText: 'Tavily API key (optional)',
                    hintText: 'tvly-… for Tavily Search',
                    helperText:
                        'Optional; DuckDuckGo (instant & Lite) works automatically without a key.',
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureTavily
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _obscureTavily = !_obscureTavily),
                    ),
                  ),
                  onChanged: (v) {
                    _tavilyKey = v.trim();
                    StorageService.setSetting('tavilyApiKey', _tavilyKey);
                  },
                ),
              ],
            ),
            _section(
              'Long-Term Memory',
              Icons.psychology_outlined,
              const Color(0xFF10B981),
              [
                FutureBuilder<List<String>>(
                  future: _memFuture,
                  builder: (ctx, snap) {
                    final facts = snap.data ?? [];
                    if (facts.isEmpty) {
                      return Text(
                        'Nothing remembered yet. Use /remember <fact> in chat.',
                        style: TextStyle(fontSize: 12.5, color: cs.secondary),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final f in facts.take(10))
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    f,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  tooltip: 'Forget',
                                  onPressed: () async {
                                    await MemoryService.forget(f);
                                    _refreshMemory();
                                  },
                                ),
                              ],
                            ),
                          ),
                        TextButton.icon(
                          onPressed: () async {
                            await MemoryService.clear();
                            _refreshMemory();
                          },
                          icon: const Icon(Icons.delete_sweep, size: 17),
                          label: const Text('Clear all memories'),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ],

          if (_showCat('mail')) ...[
            _section(
              'Auto Email (SMTP)',
              Icons.mail_outline,
              const Color(0xFFF97316),
              [
                Text(
                  'Google → 2-Step Verification → App passwords → paste the 16-letter code. Stored on-device only.',
                  style: TextStyle(fontSize: 12, color: cs.secondary),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _gmailUser,
                  decoration: const InputDecoration(labelText: 'Gmail address'),
                  onChanged: (v) => _gmailUser = v,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: _gmailPass,
                  obscureText: _obscureGmail,
                  decoration: InputDecoration(
                    labelText: 'App password',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureGmail ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _obscureGmail = !_obscureGmail),
                    ),
                  ),
                  onChanged: (v) => _gmailPass = v,
                ),
              ],
            ),
            _section(
              'Data & Diagnostics',
              Icons.storage_outlined,
              Colors.redAccent,
              [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                  ),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Clear all chats?'),
                        content: const Text(
                          'This permanently deletes all saved conversations.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                            ),
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await StorageService.clearAll();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('All chats cleared.')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_forever_outlined, size: 18),
                  label: const Text('Clear chat history'),
                ),
                const SizedBox(height: 10),
                Text(
                  '${AppConfig.appName} v${AppConfig.appVersion}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  'Video generation excluded by design. Prompts/queries go to the Render backend / Pollinations AI / search providers. Local chats stay on device unless you share/export.',
                  style: TextStyle(fontSize: 11.5, color: cs.secondary),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
