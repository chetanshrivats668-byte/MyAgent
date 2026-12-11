import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../config/api_config.dart';
import '../models/agent_persona.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/project.dart';
import '../models/search_result.dart';
import '../services/contact_service.dart';
import '../services/deep_research_service.dart';
import '../services/device_action_service.dart';
import '../services/device_control_service.dart';
import '../services/bg.dart';
import '../services/app_state.dart';
import '../services/notify_service.dart';
import '../services/export_service.dart';
import '../services/file_intake_service.dart';
import '../services/image_edit_service.dart';
import '../services/job_service.dart';
import '../services/memory_service.dart';
import '../services/nvidia_service.dart';
import '../services/pdf_service.dart';
import '../services/plugin_service.dart';
import '../services/pollinations_service.dart';
import '../services/pptx_service.dart';
import '../services/project_service.dart';
import '../services/reminder_service.dart';
import '../services/skills_service.dart';
import '../services/storage_service.dart';
import '../services/teammate_service.dart';
import '../services/tool_router_service.dart';
import '../services/voice_service.dart';
import '../services/web_search_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/grok_blobs.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_composer.dart';
import '../widgets/thinking_bubble.dart';
import 'canvas_screen.dart';
import 'jobs_screen.dart';
import 'preview_screen.dart';
import 'reminders_screen.dart';
import 'settings_screen.dart';
import 'skills_screen.dart';
import 'terminal_screen.dart';

class ChatScreen extends StatefulWidget {
  final VoidCallback onSignOut;
  final VoidCallback onThemeToggle;
  final String? initialPersonaId;
  final String? openConversationId;
  final bool openImageStudio;
  final String? initialPrompt;
  const ChatScreen({
    super.key,
    required this.onSignOut,
    required this.onThemeToggle,
    this.initialPersonaId,
    this.openConversationId,
    this.openImageStudio = false,
    this.initialPrompt,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final _nvidia = NvidiaService();
  final _pollinations = PollinationsService();
  final _voice = VoiceService();
  final _uuid = const Uuid();

  List<Conversation> _convs = [];
  Conversation? _current;
  String _personaId = 'study';
  bool _loading = false;
  bool _searching = false;
  bool _listening = false;
  String? _speakingId;
  XFile? _attachedImage;
  File? _attachedFile;
  List<String> _followUps = [];
  bool _handsFree = false;
  bool _dismissedKeyBanner = false;
  String? _selectedChatModel;

  bool get _autoSearch => StorageService.setting('autoSearch', true);
  String get _providerName => StorageService.setting('provider', 'DuckDuckGo');
  bool get _autoSpeak =>
      StorageService.setting('autoSpeak', false) || _handsFree;

  @override
  void initState() {
    super.initState();
    _personaId =
        widget.initialPersonaId ??
        StorageService.setting('defaultPersona', 'study');
    _handsFree = StorageService.setting('handsFree', false);
    final savedModel = StorageService.setting('nvidiaModel', '').trim();
    _selectedChatModel =
        savedModel.isNotEmpty && backendChatModels.contains(savedModel)
        ? savedModel
        : null;
    _convs = StorageService.loadConversations();
    if (widget.openConversationId != null) {
      final found = _convs.where((c) => c.id == widget.openConversationId);
      if (found.isNotEmpty) {
        _current = found.first;
        _personaId = _current!.personaId;
      }
    }
    if (_current == null) {
      if (_convs.isNotEmpty &&
          widget.initialPersonaId == null &&
          widget.openConversationId == null) {
        _current = _convs.first;
        _personaId = _current!.personaId;
      } else {
        _newChat(personaId: _personaId);
      }
    }
    _voice.initSpeech();
    _checkReminders();
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      _ctrl.text = widget.initialPrompt!;
    }
    if (widget.openImageStudio) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPollinationsSheet();
      });
    }
  }

  Future<void> _checkReminders() async {
    try {
      final due = await ReminderService.due();
      for (final r in due) {
        if (_current == null) break;
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content: '⏰ Reminder: ${r['text']}',
            timestamp: DateTime.now(),
            personaId: _personaId,
          ),
        );
        await ReminderService.markDone(r['id'].toString());
        try {
          await NotifyService.show('Reminder', r['text'].toString());
        } catch (_) {}
        if (_autoSpeak) {
          try {
            await _voice.speak('Reminder: ${r['text']}');
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<bool> _confirm(String title, String body) async {
    final v = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    return v == true;
  }

  /// Posts a system notification when a bot task finishes while the app
  /// is backgrounded. No-op in foreground (the result is on screen).
  Future<void> _doneNotify(String title, String body) async {
    if (AppState.isForeground) return;
    try {
      await NotifyService.show(
        title,
        body.length > 180 ? '${body.substring(0, 180)}…' : body,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _voice.stop();
    super.dispose();
  }

  void _newChat({String? personaId}) {
    if (personaId != null) _personaId = personaId;
    final c = Conversation(
      id: _uuid.v4(),
      title: 'New chat',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      personaId: _personaId,
    );
    setState(() {
      _current = c;
      _followUps = [];
      _attachedImage = null;
      _attachedFile = null;
      _convs.insert(0, c);
    });
    StorageService.saveConversation(c);
  }

  void _scrollDown() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  WebSearchService _searchService() {
    SearchProvider primary = DuckDuckGoProvider();
    SearchProvider? f1;
    SearchProvider? f2;
    if (_providerName == 'Tavily') {
      primary = TavilyProvider();
      f1 = DuckDuckGoProvider();
    } else if (_providerName == 'SearXNG') {
      primary = SearxngProvider(
        instance: StorageService.setting(
          'searxngInstance',
          defaultSearxngInstance,
        ),
      );
      f1 = DuckDuckGoProvider();
      if (tavilyApiKey.isNotEmpty) f1 = TavilyProvider();
    } else {
      if (tavilyApiKey.isNotEmpty) f1 = TavilyProvider();
      f2 = SearxngProvider(
        instance: StorageService.setting(
          'searxngInstance',
          defaultSearxngInstance,
        ),
      );
    }
    return WebSearchService(primary: primary, fallback: f1, fallback2: f2);
  }

  Future<void> _promptGatewayKey({String? retryPrompt}) async {
    final existing = StorageService.setting('gatewayApiKey', '');
    final ctrl = TextEditingController(text: existing);
    String? statusMsg;
    bool statusOk = false;
    bool testing = false;
    final savedAndTested = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Render Gateway API Key'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'https://nvidia-backend-gsgj.onrender.com requires your Gateway API key on POST /v1/chat/* (otherwise it returns HTTP 401: invalid gateway API key).',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Gateway API key',
                  hintText: 'Paste key (auto-strips Bearer prefix)',
                ),
              ),
              if (statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  statusMsg!,
                  style: TextStyle(
                    fontSize: 12,
                    color: statusOk ? Colors.green : Colors.redAccent,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: testing ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: testing
                  ? null
                  : () async {
                      final clean = NvidiaService.normalizeGatewayKey(
                        ctrl.text,
                      );
                      setDlg(() {
                        testing = true;
                        statusMsg = null;
                      });
                      final diag = await _nvidia.testConnection(
                        testKey: clean,
                      );
                      if (diag.ok && clean.isNotEmpty) {
                        await StorageService.setSetting(
                          'gatewayApiKey',
                          clean,
                        );
                      }
                      if (!ctx.mounted) return;
                      setDlg(() {
                        testing = false;
                        statusOk = diag.ok;
                        statusMsg = diag.summary;
                      });
                    },
              child: Text(testing ? 'Testing…' : 'Test'),
            ),
            FilledButton(
              onPressed: testing
                  ? null
                  : () async {
                      final clean = NvidiaService.normalizeGatewayKey(
                        ctrl.text,
                      );
                      await StorageService.setSetting('gatewayApiKey', clean);
                      if (ctx.mounted) Navigator.pop(ctx, clean.isNotEmpty);
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (!mounted) return;
    setState(() {});
    if (savedAndTested == true &&
        retryPrompt != null &&
        retryPrompt.trim().isNotEmpty &&
        !_loading) {
      await _send(overrideText: retryPrompt, isRetry: true);
    }
  }

  String _activeChatModel() {
    final chosen = _selectedChatModel?.trim() ?? '';
    if (chosen.isNotEmpty && backendChatModels.contains(chosen)) return chosen;
    final stored = StorageService.setting('nvidiaModel', '').trim();
    if (stored.isNotEmpty && backendChatModels.contains(stored)) return stored;
    return personaById(_personaId).modelId;
  }

  String _shortModelLabel(String modelId) =>
      backendChatModelLabels[modelId] ?? modelId.split('/').last;

  Future<void> _showModelPicker() async {
    final current = _activeChatModel();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          children: [
            const Text(
              'Select Chat Model',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Image attachments auto-route to Inkling 2 Small / MiniMax M3.1 Flash / Step 5 Preview for that message only.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(ctx).colorScheme.secondary,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: const Icon(Icons.auto_fix_high),
              title: const Text('Auto (Per persona)'),
              subtitle: Text(
                'Uses ${personaById(_personaId).modelId} for ${personaById(_personaId).name}',
              ),
              trailing: _selectedChatModel == null
                  ? const Icon(Icons.check_circle, color: Colors.green)
                  : null,
              onTap: () async {
                Navigator.pop(ctx);
                setState(() => _selectedChatModel = null);
                await StorageService.setSetting('nvidiaModel', '');
              },
            ),
            for (final m in backendChatModels)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Icon(
                  NvidiaService.isImageUnderstandingModel(m)
                      ? Icons.image_search
                      : Icons.memory,
                ),
                title: Text(
                  backendChatModelLabels[m] ?? m,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(m, style: const TextStyle(fontSize: 11.5)),
                trailing: current == m && _selectedChatModel != null
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  setState(() => _selectedChatModel = m);
                  await StorageService.setSetting('nvidiaModel', m);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _send({String? overrideText, bool isRetry = false}) async {
    final text = (overrideText ?? _ctrl.text).trim();
    if (text.isEmpty || _loading || _current == null) return;
    FocusScope.of(context).unfocus();

    // Device actions first (no AI call).
    final action = DeviceActionService.parse(text);
    if (action != null && action.isCall) {
      final userMsg = ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
        personaId: _personaId,
      );
      _append(userMsg);
      // Contact-name calling: search phone contacts, confirm, dial.
      if (action.contactQuery != null) {
        await _handleContactCall(action.contactQuery!);
        _ctrl.clear();
        return;
      }
      final err = await DeviceActionService.openDialer(
        number: action.phoneNumber,
      );
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              err ??
              (action.phoneNumber == null
                  ? 'Opened the dialer.'
                  : 'Opened the dialer with ${action.phoneNumber} prefilled. Confirm in the dialer to call.'),
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }

    // Full device control (no AI call needed).
    if (await _handleDeviceControl(text)) return;

    // ── Slash-command router ────────────────────────────────────────────────
    final lower = text.toLowerCase();

    // /report <data>
    if (lower.startsWith('/report ')) {
      await _handleReport(text);
      return;
    }
    // /flashcard <data>
    if (lower.startsWith('/flashcard ')) {
      await _handleFlashcard(text);
      return;
    }
    // /flowchart <description>
    if (lower.startsWith('/flowchart ')) {
      await _handleFlowchart(text);
      return;
    }
    // Productivity + AI commands (all local, no video generation).
    if (lower.startsWith('/translate ')) {
      await _handleTranslate(text);
      return;
    }
    if (lower.startsWith('/write ')) {
      await _handleSimple(
        text,
        '/write ',
        'You are a professional writer. Write clearly with structure.',
        _activeChatModel(),
        1500,
      );
      return;
    }
    if (lower.startsWith('/rewrite ')) {
      await _handleSimple(
        text,
        '/rewrite ',
        'You are an editor. Rewrite preserving meaning, improving clarity.',
        _activeChatModel(),
        1500,
      );
      return;
    }
    if (lower.startsWith('/summarize ')) {
      await _handleSimple(
        text,
        '/summarize ',
        'Summarize concisely with key points and bullets.',
        _activeChatModel(),
        1500,
      );
      return;
    }
    if (lower.startsWith('/explain ')) {
      await _handleSimple(
        text,
        '/explain ',
        'Explain step by step with headings, examples, and a short summary.',
        _activeChatModel(),
        1500,
      );
      return;
    }
    if (lower.startsWith('/joke ') || lower.startsWith('/humor ')) {
      final prefix = lower.startsWith('/joke ') ? '/joke ' : '/humor ';
      await _handleSimple(
        text,
        prefix,
        'You are witty and funny. Keep it clean and clever.',
        _activeChatModel(),
        600,
        temperature: 1.0,
      );
      return;
    }
    if (lower.startsWith('/math ')) {
      await _handleSimple(
        text,
        '/math ',
        'Solve math/science step by step. Show all steps, then the final answer.',
        _activeChatModel(),
        1500,
      );
      return;
    }
    if (lower.startsWith('/deep ')) {
      await _handleDeep(text.substring('/deep '.length).trim());
      return;
    }
    if (lower.startsWith('/news ')) {
      await _handleNews(text.substring('/news '.length).trim());
      return;
    }
    if (lower.startsWith('/x ')) {
      await _handleX(text.substring('/x '.length).trim());
      return;
    }
    if (lower.startsWith('/factcheck ') || lower.startsWith('/fact-check ')) {
      final claim = lower.startsWith('/factcheck ')
          ? text.substring('/factcheck '.length).trim()
          : text.substring('/fact-check '.length).trim();
      await _handleFactCheck(claim);
      return;
    }
    if (lower.startsWith('/multi ')) {
      await _handleMulti(text.substring('/multi '.length).trim());
      return;
    }
    if (lower.startsWith('/plan ')) {
      await _handlePlan(text.substring('/plan '.length).trim());
      return;
    }
    if (lower.startsWith('/tool ')) {
      await _handleTool(text.substring('/tool '.length).trim());
      return;
    }
    if (lower.startsWith('/plugin')) {
      await _handlePlugin(text);
      return;
    }
    if (lower.startsWith('/job ')) {
      await _handleJob(text.substring('/job '.length).trim());
      return;
    }
    if (lower == '/jobs') {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const JobsScreen()),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/remember ')) {
      await MemoryService.remember(text.substring('/remember '.length).trim());
      _appendUser(text);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '🧠 Saved to long-term memory.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/forget ')) {
      await MemoryService.forget(text.substring('/forget '.length).trim());
      _appendUser(text);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '🧠 Memory updated.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/skill ')) {
      await _handleSkill(text);
      return;
    }
    if (lower.startsWith('/remind ')) {
      await _handleRemind(text.substring('/remind '.length).trim());
      return;
    }
    if (lower.startsWith('/file ')) {
      await _handleFileGen(text.substring('/file '.length).trim());
      return;
    }
    if (lower.startsWith('/email ')) {
      await _handleEmail(text.substring('/email '.length).trim());
      return;
    }
    if (lower.startsWith('/calendar ') || lower.startsWith('/event ')) {
      final p = lower.startsWith('/calendar ')
          ? text.substring('/calendar '.length).trim()
          : text.substring('/event '.length).trim();
      await _handleCalendar(p);
      return;
    }
    if (lower == '/image' || lower == '/imagine') {
      _ctrl.clear();
      await _openPollinationsSheet();
      return;
    }
    if (lower == '/plugins') {
      await _handlePlugin('/plugin list');
      return;
    }
    if (lower.startsWith('/edit ') ||
        lower.startsWith('/bg ') ||
        lower.startsWith('/img2img ')) {
      await _handleImageEdit(text);
      return;
    }
    if (lower.startsWith('/canvas')) {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CanvasScreen()),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/terminal')) {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const TerminalScreen()),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/skills')) {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SkillsScreen()),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/reminders')) {
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RemindersScreen()),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/teammates')) {
      _appendUser(text);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: TeammateService.describe(),
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }
    if (lower.startsWith('/export')) {
      await _handleExport();
      return;
    }
    if (lower.startsWith('/share ')) {
      final msg = text.substring('/share '.length).trim();
      _appendUser(text);
      try {
        await SharePlus.instance.share(ShareParams(text: msg));
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content: '📤 Shared via system sheet.',
            timestamp: DateTime.now(),
            personaId: _personaId,
          ),
        );
      } catch (e) {
        _appendError('Share failed: $e');
      }
      _ctrl.clear();
      return;
    }
    // Skills reuse: /<skillName> <input>
    if (text.startsWith('/') && !text.contains(' ')) {
      // bare /skill lookup handled below with input empty
    }
    if (text.startsWith('/')) {
      final sp = text.indexOf(' ');
      final name = (sp == -1 ? text.substring(1) : text.substring(1, sp))
          .toLowerCase();
      final saved = await SkillsService.get(name);
      if (saved != null) {
        final input = sp == -1 ? '' : text.substring(sp + 1).trim();
        await _handleSimple(
          '$saved\n\n$input',
          '',
          saved,
          _activeChatModel(),
          1500,
          echoOriginal: text,
        );
        return;
      }
    }
    // /pdf  — legacy PDF command (conversation export)
    if (lower.startsWith('/pdf') ||
        lower.contains('create a pdf') ||
        lower.contains('export a research report') ||
        lower.contains('make a pdf') ||
        lower.contains('generate pdf')) {
      await _handlePdfCommand(text);
      return;
    }
    // pptx / slides — natural language ("make a pptx on…", "create slides…").
    if (lower.startsWith('/ppt ') ||
        lower.contains('pptx') ||
        lower.contains('powerpoint') ||
        lower.contains('create slides') ||
        lower.contains('make slides') ||
        (lower.contains('slide') &&
            (lower.contains('make') ||
                lower.contains('create') ||
                lower.contains('generate')))) {
      await _handlePptx(text);
      return;
    }
    // HTML file ("make an html page…", "create a website…").
    if (lower.startsWith('/html ') ||
        ((lower.contains('html') ||
                lower.contains('webpage') ||
                lower.contains('website') ||
                lower.contains('landing page')) &&
            (lower.contains('make') ||
                lower.contains('create') ||
                lower.contains('generate') ||
                lower.contains('build')))) {
      await _handleHtmlFile(text);
      return;
    }
    // Spreadsheet ("make an excel sheet…", "create csv…").
    if (lower.startsWith('/sheet ') ||
        ((lower.contains('excel') ||
                lower.contains('spreadsheet') ||
                lower.contains('.csv') ||
                lower.contains('csv file')) &&
            (lower.contains('make') ||
                lower.contains('create') ||
                lower.contains('generate')))) {
      await _handleSheet(text);
      return;
    }
    // /image <prompt> + natural language ("make an image of…", "draw me…", "imagine…").
    final imgPrompt = ImageEditService.extractPrompt(text);
    if (imgPrompt != null) {
      await _handleImageGen(imgPrompt, userMessageText: text);
      return;
    }
    // ────────────────────────────────────────────────────────────────────────

    final conv = _current!;
    if (!isRetry) {
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: conv.id,
          role: 'user',
          content: text,
          timestamp: DateTime.now(),
          personaId: _personaId,
          localImagePath: _attachedImage?.path,
        ),
      );
      _ctrl.clear();
    }

    setState(() => _loading = true);
    List<SearchResult> results = [];
    try {
      final needsSearch =
          _autoSearch && shouldSearch(text) || text.startsWith('/search ');
      if (needsSearch) {
        setState(() => _searching = true);
        try {
          results = await _searchService().search(buildQuery(text));
        } catch (e) {
          _append(
            ChatMessage(
              id: _uuid.v4(),
              conversationId: conv.id,
              role: 'assistant',
              content:
                  'I could not verify current information (search failed: $e). Answering from model knowledge — treat as unverified.',
              timestamp: DateTime.now(),
              personaId: _personaId,
            ),
          );
        } finally {
          setState(() => _searching = false);
        }
      }

      final history = conv.messages.where((m) => !m.hasError).toList();
      List<Map<String, dynamic>> payload;
      String? modelOverride;
      String userText = text;
      // Attached generic file (pdf/txt/csv/code/audio) -> inject extracted text.
      if (_attachedFile != null) {
        try {
          final f = _attachedFile!;
          final ext = f.path.split('.').last.toLowerCase();
          if (['mp3', 'wav', 'm4a', 'ogg', 'flac'].contains(ext)) {
            final tr = await _nvidia.transcribeAudio(filePath: f.path);
            userText =
                '$text\n\n[Audio transcription of ${f.path.split(Platform.pathSeparator).last}]:\n$tr';
          } else {
            final content = await FileIntakeService.readAsText(f);
            final shown = ext == 'csv'
                ? FileIntakeService.csvPreview(content)
                : content;
            userText =
                '$text\n\n[Attached file ${f.path.split(Platform.pathSeparator).last}]:\n$shown';
          }
        } catch (e) {
          userText = '$text\n\n[File attach failed: $e]';
        }
      }
      final activeChatModel = _activeChatModel();
      final hadAttachedImage = _attachedImage != null;
      if (_attachedImage != null) {
        final bytes = await _attachedImage!.readAsBytes();
        final b64 = base64Encode(bytes);
        final mime = _attachedImage!.mimeType ?? 'image/jpeg';
        var visionText = userText;
        // Diagram/chart mode: specialized prompt.
        if (userText.toLowerCase().contains('diagram') ||
            userText.toLowerCase().contains('chart') ||
            userText.toLowerCase().contains('graph')) {
          visionText =
              'Analyze this diagram/chart in detail (axes, values, trends, anomalies, takeaways): $userText';
        }
        payload = _nvidia.buildVisionMessages(
          personaId: _personaId,
          history: history,
          userText: visionText,
          imageDataUrl: 'data:$mime;base64,$b64',
        );
        // Redirect non-vision models to image-understanding models for this message only.
        modelOverride = NvidiaService.resolveModelForRequest(
          selectedModel: activeChatModel,
          hasImage: true,
        );
      } else {
        final mem = await MemoryService.memoryBlock();
        final ci = MemoryService.customInstructions();
        final effort = StorageService.setting('reasoningEffort', 'medium');
        payload = _nvidia.buildMessages(
          personaId: _personaId,
          history: history,
          userText: userText,
          evidenceBlock: results.isEmpty
              ? null
              : WebSearchService.evidenceBlock(results),
          memoryBlock: mem.isEmpty ? null : mem,
          customInstructions: ci.isEmpty ? null : ci,
          reasoningEffort: effort,
        );
        modelOverride = activeChatModel;
      }

      final style = StorageService.setting('responseStyle', 'balanced');
      final extra = style == 'concise'
          ? '\nBe concise.'
          : style == 'detailed'
          ? '\nBe detailed with headings.'
          : style == 'funny'
          ? '\nBe witty and humorous while staying helpful.'
          : '';
      if (extra.isNotEmpty) {
        payload[0] = {
          'role': 'system',
          'content': '${payload[0]['content']}$extra',
        };
      }

      var temp = 0.7;
      final creativity = StorageService.setting('creativity', 0.7);
      temp = creativity.clamp(0.0, 1.5);
      final reply = await _nvidia.complete(
        messages: payload,
        modelOverride: modelOverride,
        temperature: temp,
      );
      _attachedImage = null;
      _attachedFile = null;
      if (hadAttachedImage &&
          modelOverride != activeChatModel &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Image understood via ${_shortModelLabel(modelOverride)}. Chat continues on ${_shortModelLabel(activeChatModel)}.',
            ),
          ),
        );
      }
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: conv.id,
          role: 'assistant',
          content: reply,
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: results
              .map(
                (r) => SourceCitation(
                  title: r.title,
                  url: r.url,
                  domain: r.domain,
                  publishedDate: r.publishedDate,
                ),
              )
              .toList(),
        ),
      );
      if (_autoSpeak) {
        try {
          await _voice.speak(reply);
        } catch (_) {}
      }
      // Follow-up research questions (fire-and-forget).
      try {
        final dr = DeepResearchService(ai: _nvidia);
        _followUps = await dr.followUps(text, reply);
        if (mounted) setState(() {});
      } catch (_) {}
      if (conv.messages.length <= 2) {
        conv.title = text.length > 42 ? '${text.substring(0, 42)}…' : text;
      }
      // Hands-free loop: keep listening after reply.
      if (_handsFree && mounted) {
        await _onMic();
      }
    } catch (e) {
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: conv.id,
          role: 'assistant',
          content: 'Request failed.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: e.toString(),
        ),
      );
    } finally {
      setState(() => _loading = false);
      _persist();
      _scrollDown();
    }
  }

  void _append(ChatMessage m) {
    setState(() {
      _current!.messages.add(m);
      _current!.updatedAt = DateTime.now();
      _current!.personaId = _personaId;
    });
    _persist();
    _scrollDown();
  }

  void _persist() {
    if (_current != null) {
      StorageService.saveConversation(_current!);
      setState(() {
        _convs = StorageService.loadConversations();
        _current = _convs.firstWhere(
          (c) => c.id == _current!.id,
          orElse: () => _current!,
        );
      });
    }
  }

  // ── /report <data> ────────────────────────────────────────────────────────
  Future<void> _handleReport(String text) async {
    final data = text.substring('/report '.length).trim();
    if (data.isEmpty) return;
    _appendUser(text);
    setState(() => _loading = true);
    try {
      final messages = [
        {
          'role': 'system',
          'content':
              'You are a professional report writer. When given data or a topic, '
              'produce a well-structured formal report with sections: '
              'Executive Summary, Key Findings, Details, and Conclusion. '
              'Use markdown headings (##) and bullet points (-).',
        },
        {'role': 'user', 'content': 'Write a detailed report on:\n\n$data'},
      ];
      final reply = await _nvidia.complete(
        messages: messages,
        modelOverride: _activeChatModel(),
        maxTokens: 2048,
      );
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '📄 Report generated — sharing PDF now.\n\n$reply',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      final title = data.length > 50 ? '${data.substring(0, 50)}…' : data;
      final err = await PdfService.shareReport(title, reply);
      if (err != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(err)));
      }
    } catch (e) {
      _appendError('Report generation failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  // ── /flashcard <data> ────────────────────────────────────────────────────
  Future<void> _handleFlashcard(String text) async {
    final data = text.substring('/flashcard '.length).trim();
    if (data.isEmpty) return;
    _appendUser(text);
    setState(() => _loading = true);
    try {
      final messages = [
        {
          'role': 'system',
          'content':
              'You are a study-flashcard creator. Given any text or topic, '
              'produce ONLY flashcard pairs in exactly this format:\n'
              'Q: <question>\n'
              'A: <answer>\n'
              'Generate at least 10 pairs. No extra commentary.',
        },
        {'role': 'user', 'content': 'Create flashcards for:\n\n$data'},
      ];
      final reply = await _nvidia.complete(
        messages: messages,
        modelOverride: _activeChatModel(),
        maxTokens: 2048,
      );
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '🃏 Flashcards generated — sharing PDF now.\n\n$reply',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      final err = await PdfService.shareFlashcards(data, reply);
      if (err != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(err)));
      }
    } catch (e) {
      _appendError('Flashcard generation failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  // ── /flowchart <description> ──────────────────────────────────────────────
  Future<void> _handleFlowchart(String text) async {
    final desc = text.substring('/flowchart '.length).trim();
    if (desc.isEmpty) return;
    _appendUser(text);
    setState(() => _loading = true);
    try {
      final messages = [
        {
          'role': 'system',
          'content':
              'You are a diagram expert. When given a description, output ONLY '
              'valid Mermaid.js diagram syntax — no explanation, no markdown '
              'code fences, no extra text. Start directly with the diagram type '
              '(e.g., flowchart TD, sequenceDiagram, classDiagram, etc.).',
        },
        {'role': 'user', 'content': 'Create a Mermaid diagram for:\n\n$desc'},
      ];
      final mermaid = await _nvidia.complete(
        messages: messages,
        modelOverride: _activeChatModel(),
        maxTokens: 1024,
      );
      // Strip any accidental code fences the model may have added
      final clean = mermaid
          .replaceAll('```mermaid', '')
          .replaceAll('```', '')
          .trim();
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '🔀 Flowchart generated — opening diagram preview.\n\n```\n$clean\n```',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      final title = desc.length > 40 ? '${desc.substring(0, 40)}…' : desc;
      final html = PdfService.flowchartHtml(title, clean);
      final htmlPath = await ExportService.saveTextFile('flowchart.html', html);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PreviewScreen.html(
              title: title,
              filePath: htmlPath,
              html: html,
            ),
          ),
        );
      }
    } catch (e) {
      _appendError('Flowchart generation failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  /// Full device control (req: rename, hotspot, internet, flash, battery…).
  /// Returns true when the text was a device command (handled, no AI call).
  Future<bool> _handleDeviceControl(String text) async {
    final rename = DeviceControlService.parseRename(text);
    final hotspot = DeviceControlService.parseHotspot(text);
    final internet = DeviceControlService.parseInternet(text);
    final flash = DeviceControlService.parseFlashlight(text);
    final battery = DeviceControlService.parseBattery(text);
    final info = DeviceControlService.parseDeviceInfo(text);
    if (rename == null &&
        hotspot == null &&
        internet == null &&
        flash == null &&
        !battery &&
        !info) {
      return false;
    }
    _appendUser(text);
    _ctrl.clear();

    Future<void> say(String msg, {String? error}) async {
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: msg,
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: error,
        ),
      );
      await _doneNotify('Device', msg);
    }

    // Read-only queries run immediately — no approval needed.
    if (battery) {
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.battery());
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }
    if (info) {
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.deviceInfo());
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }
    if (internet == 'status') {
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.internetStatus());
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }

    // System-visible changes need one explicit approval.
    if (rename != null) {
      if (!await _confirm(
        'Rename device to "$rename"?',
        'Sets the Bluetooth device name (Android exposes no other rename API).',
      )) {
        await say('Cancelled. Name unchanged.');
        return true;
      }
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.renameDevice(rename));
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }
    if (hotspot != null) {
      if (!await _confirm(
        'Turn hotspot ${hotspot ? 'ON' : 'OFF'}?',
        'Starts a local-only hotspot (stock Android blocks internet-sharing hotspots for apps).',
      )) {
        await say('Cancelled. Hotspot unchanged.');
        return true;
      }
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.hotspot(hotspot));
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }
    if (flash != null) {
      setState(() => _loading = true);
      try {
        await say(await DeviceControlService.flashlight(flash));
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return true;
    }
    // internet == 'panel': OS blocks direct toggles — open system panel.
    if (!await _confirm(
      'Open Internet settings?',
      'Android blocks apps from toggling Wi-Fi/data directly. I\'ll open the system panel for one-tap change.',
    )) {
      await say('Cancelled.');
      return true;
    }
    setState(() => _loading = true);
    try {
      await say(await DeviceControlService.openInternetPanel());
    } finally {
      setState(() => _loading = false);
      _persist();
    }
    return true;
  }

  /// Contact-name calling (req 9): "call mom" searches contacts, confirms, dials.
  Future<void> _handleContactCall(String query) async {
    setState(() => _loading = true);
    try {
      final matches = await ContactService.searchByName(query);
      if (matches.isEmpty) {
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content:
                'No contact found for "$query". Check the spelling or type digits directly (e.g. Call 9876543210).',
            timestamp: DateTime.now(),
            personaId: _personaId,
          ),
        );
        return;
      }
      final m = matches.first;
      final number = m.phones.length == 1
          ? m.phones.first
          : await _pickNumber(m.name, m.phones);
      if (number == null) return;
      final ok = await _confirm('Call ${m.name}?', number);
      if (!ok) {
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content: 'Cancelled. No call placed.',
            timestamp: DateTime.now(),
            personaId: _personaId,
          ),
        );
        return;
      }
      final err = await DeviceActionService.openDialer(number: number);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              err ??
              'Calling ${m.name} — dialer opened with $number prefilled. Confirm in the dialer to call.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: err,
        ),
      );
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<String?> _pickNumber(String name, List<String> phones) async {
    if (phones.length == 1) return phones.first;
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Call $name?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in phones)
              ListTile(title: Text(p), onTap: () => Navigator.pop(context, p)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  /// Long-press save (req 5): save any AI artifact to a project.
  Future<void> _saveMessageToProject(ChatMessage m) async {
    final projects = await ProjectService.all();
    if (!mounted) return;
    String? projectId;
    if (projects.isEmpty) {
      final name = await showDialog<String>(
        context: context,
        builder: (_) {
          final c = TextEditingController(text: 'My project');
          return AlertDialog(
            title: const Text('Create project'),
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
                child: const Text('Create + save'),
              ),
            ],
          );
        },
      );
      if (name == null || name.isEmpty) return;
      final p = await ProjectService.create(name);
      projectId = p.id;
    } else {
      projectId = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Save to project'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in projects)
                  ListTile(
                    title: Text(p.name),
                    subtitle: Text('${p.artifacts.length} items'),
                    onTap: () => Navigator.pop(context, p.id),
                  ),
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('New project…'),
                  onTap: () => Navigator.pop(context, '+new'),
                ),
              ],
            ),
          ),
        ),
      );
      if (projectId == null) return;
      if (!mounted) return;
      if (projectId == '+new') {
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
        if (name == null || name.isEmpty) return;
        projectId = (await ProjectService.create(name)).id;
      }
    }
    final kind = m.generatedImageUrl != null
        ? 'image'
        : (m.localImagePath != null ? 'image' : 'text');
    final title = m.content.length > 48
        ? '${m.content.substring(0, 48)}…'
        : (m.content.isEmpty ? 'Saved output' : m.content);
    await ProjectService.addArtifact(
      projectId,
      ProjectArtifact(
        id: _uuid.v4(),
        kind: kind,
        title: title,
        content: m.content,
        url: m.generatedImageUrl,
        filePath: m.localImagePath,
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Saved to project.')));
    }
  }

  // ── Generic AI helpers (writing/translation/explain/…) ────────────────────
  Future<void> _handleSimple(
    String text,
    String prefix,
    String sys,
    String model,
    int maxTokens, {
    double temperature = 0.7,
    String? echoOriginal,
  }) async {
    // Mybot natural voice for every helper answer.
    const tone =
        '\nVoice: natural, warm, direct. Match energy, keep it short unless depth is earned. '
        '1–4 emojis only when they add warmth; honest over confident — say "I don\'t know" rather than bluffing.';
    sys = '$sys$tone';
    var data = prefix.isEmpty ? text : text.substring(prefix.length).trim();
    if (data.isEmpty) return;
    // Long-doc map-reduce for big inputs.
    final chunks = FileIntakeService.chunk(data);
    _appendUser(echoOriginal ?? text);
    setState(() => _loading = true);
    try {
      final mem = await MemoryService.memoryBlock();
      String reply;
      if (chunks.length > 1) {
        final parts = <String>[];
        for (final c in chunks) {
          final r = await _nvidia.complete(
            messages: [
              {'role': 'system', 'content': sys},
              {'role': 'user', 'content': c},
            ],
            modelOverride: model,
            temperature: temperature,
            maxTokens: 1024,
          );
          parts.add(r);
        }
        reply = await _nvidia.complete(
          messages: [
            {
              'role': 'system',
              'content':
                  '$sys Combine the partial results into one coherent answer.',
            },
            {'role': 'user', 'content': parts.join('\n\n---\n\n')},
          ],
          modelOverride: model,
          temperature: temperature,
          maxTokens: maxTokens,
        );
      } else {
        reply = await _nvidia.complete(
          messages: [
            {'role': 'system', 'content': mem.isEmpty ? sys : '$sys\n\n$mem'},
            {'role': 'user', 'content': data},
          ],
          modelOverride: model,
          temperature: temperature,
          maxTokens: maxTokens,
        );
      }
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: reply,
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      if (_autoSpeak) {
        try {
          await _voice.speak(reply);
        } catch (_) {}
      }
    } catch (e) {
      _appendError('Failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<void> _handleTranslate(String text) async {
    // /translate <lang> <text>  OR  /translate <text> (auto-detect, English default target note)
    final rest = text.substring('/translate '.length).trim();
    if (rest.isEmpty) return;
    var target = StorageService.setting('translateTarget', 'English');
    var data = rest;
    final sp = rest.indexOf(' ');
    if (sp > 0) {
      final maybeLang = rest.substring(0, sp).trim();
      if (maybeLang.length <= 20 && !maybeLang.contains('\n')) {
        target = maybeLang;
        data = rest.substring(sp + 1).trim();
      }
    }
    await _handleSimple(
      data,
      '',
      'Translate to $target. Preserve formatting. '
          'First line: detected source language. Then the translation. '
          'Support Hindi, Gujarati, English + 20 languages.',
      _activeChatModel(),
      1500,
      echoOriginal: text,
    );
  }

  Future<void> _handleDeep(String topic) async {
    if (topic.isEmpty) return;
    _appendUser('/deep $topic');
    setState(() {
      _loading = true;
      _searching = true;
    });
    try {
      final model = _activeChatModel();
      final dr = DeepResearchService(ai: _nvidia, search: _searchService());
      final r = await dr.deep(topic, model: model);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '🔬 Deep research: $topic\n\n${r.answer}',
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: r.sources
              .map(
                (s) => SourceCitation(
                  title: s.title,
                  url: s.url,
                  domain: s.domain,
                  publishedDate: s.publishedDate,
                ),
              )
              .toList(),
        ),
      );
      _followUps = await dr.followUps(topic, r.answer, model: model);
      if (mounted) setState(() {});
      await _doneNotify('Research finished', topic);
    } catch (e) {
      _appendError('Deep research failed: $e');
    } finally {
      setState(() {
        _loading = false;
        _searching = false;
      });
      _persist();
    }
  }

  Future<void> _handleNews(String topic) async {
    if (topic.isEmpty) return;
    _appendUser('/news $topic');
    setState(() {
      _loading = true;
      _searching = true;
    });
    try {
      final dr = DeepResearchService(ai: _nvidia, search: _searchService());
      final r = await dr.news(topic, model: _activeChatModel());
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '📰 News: $topic\n\n${r.answer}',
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: r.sources
              .map(
                (s) => SourceCitation(
                  title: s.title,
                  url: s.url,
                  domain: s.domain,
                  publishedDate: s.publishedDate,
                ),
              )
              .toList(),
        ),
      );
    } catch (e) {
      _appendError('News failed: $e');
    } finally {
      setState(() {
        _loading = false;
        _searching = false;
      });
      _persist();
    }
  }

  Future<void> _handleX(String topic) async {
    if (topic.isEmpty) return;
    _appendUser('/x $topic');
    setState(() {
      _loading = true;
      _searching = true;
    });
    try {
      final dr = DeepResearchService(ai: _nvidia, search: _searchService());
      final r = await dr.xPosts(topic, model: _activeChatModel());
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '𝕏 Public posts on: $topic\n\n${r.answer}\n\n⚠️ Social chatter — verify before acting.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: r.sources
              .map(
                (s) => SourceCitation(
                  title: s.title,
                  url: s.url,
                  domain: s.domain,
                  publishedDate: s.publishedDate,
                ),
              )
              .toList(),
        ),
      );
    } catch (e) {
      _appendError('X search failed: $e');
    } finally {
      setState(() {
        _loading = false;
        _searching = false;
      });
      _persist();
    }
  }

  Future<void> _handleFactCheck(String claim) async {
    if (claim.isEmpty) return;
    _appendUser('/factcheck $claim');
    setState(() {
      _loading = true;
      _searching = true;
    });
    try {
      final dr = DeepResearchService(ai: _nvidia, search: _searchService());
      final r = await dr.factCheck(claim, model: _activeChatModel());
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '✅ Fact-check: $claim\n\n${r.answer}',
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: r.sources
              .map(
                (s) => SourceCitation(
                  title: s.title,
                  url: s.url,
                  domain: s.domain,
                  publishedDate: s.publishedDate,
                ),
              )
              .toList(),
        ),
      );
    } catch (e) {
      _appendError('Fact-check failed: $e');
    } finally {
      setState(() {
        _loading = false;
        _searching = false;
      });
      _persist();
    }
  }

  Future<void> _handleMulti(String task) async {
    if (task.isEmpty) return;
    _appendUser('/multi $task');
    setState(() => _loading = true);
    try {
      final dr = DeepResearchService(ai: _nvidia, search: _searchService());
      final r = await dr.multiAgent(task, model: _activeChatModel());
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '🤝 Multi-agent result:\n\n${r.answer}',
          timestamp: DateTime.now(),
          personaId: _personaId,
          sources: r.sources
              .map(
                (s) => SourceCitation(
                  title: s.title,
                  url: s.url,
                  domain: s.domain,
                  publishedDate: s.publishedDate,
                ),
              )
              .toList(),
        ),
      );
    } catch (e) {
      _appendError('Multi-agent failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<void> _handlePlan(String task) async {
    if (task.isEmpty) return;
    _appendUser('/plan $task');
    setState(() => _loading = true);
    try {
      final model = _activeChatModel();
      final router = ToolRouterService(ai: _nvidia);
      final steps = await router.plan(task, modelOverride: model);
      final ok = await _confirm(
        'Execute plan?',
        steps.map((s) => '• $s').join('\n'),
      );
      if (!ok) {
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content:
                'Plan cancelled.\n\n${steps.map((s) => '- $s').join('\n')}',
            timestamp: DateTime.now(),
            personaId: _personaId,
          ),
        );
        return;
      }
      final buf = StringBuffer('📋 Plan executed:\n');
      for (var i = 0; i < steps.length; i++) {
        buf.writeln('\n**Step ${i + 1}: ${steps[i]}**');
        try {
          final r = await _nvidia.complete(
            messages: [
              {'role': 'system', 'content': 'Execute this step concisely.'},
              {'role': 'user', 'content': 'Task: $task\nStep: ${steps[i]}'},
            ],
            modelOverride: model,
            maxTokens: 800,
          );
          buf.writeln(r);
        } catch (e) {
          buf.writeln('(failed: $e)');
        }
      }
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: buf.toString(),
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      await _doneNotify('Plan finished', task);
    } catch (e) {
      _appendError('Plan failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<void> _handleTool(String task) async {
    if (task.isEmpty) return;
    _appendUser('/tool $task');
    setState(() => _loading = true);
    try {
      final router = ToolRouterService(ai: _nvidia);
      final evidence = '';
      final mem = await MemoryService.memoryBlock();
      final out = await router.route(
        task,
        evidence: evidence,
        memory: mem,
        modelOverride: _activeChatModel(),
      );
      final calls = ToolRouterService.parseCalls(out);
      final buf = StringBuffer('$out\n');
      String? generatedImageUrl;
      for (final c in calls.take(4)) {
        final plugin = PluginService.byId(c.name);
        if (plugin == null) {
          buf.writeln('\n⚠️ Unknown tool ${c.name} — skipped.');
          continue;
        }
        Map<String, String> args = {};
        try {
          final decoded = jsonDecode(c.argsJson.isEmpty ? '{}' : c.argsJson);
          if (decoded is Map) {
            args = decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
          }
        } catch (_) {}
        var allowed = PluginService.autoEnabled(plugin);
        if (!allowed) {
          allowed = await _confirm(
            'Allow plugin `${plugin.title}`?',
            '${plugin.description}\n\n${c.argsJson}\n\n(Turn on auto-run for this plugin in Jobs → Plugins.)',
          );
        }
        if (!allowed) {
          buf.writeln('\n⏭️ Skipped ${c.name} (not approved).');
          continue;
        }
        PluginResult res;
        try {
          res = await plugin.run(args);
        } catch (e) {
          res = PluginResult(ok: false, message: '$e');
        }
        if (plugin.id == 'generate_image' && res.ok) {
          generatedImageUrl = res.message;
        }
        buf.writeln('\n${res.ok ? '✅' : '❌'} ${plugin.title}: ${res.message}');
      }
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: buf.toString(),
          timestamp: DateTime.now(),
          personaId: _personaId,
          generatedImageUrl: generatedImageUrl,
        ),
      );
      await _doneNotify('Tools finished', task);
    } catch (e) {
      _appendError('Tool run failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  // ── Plugins + jobs ──────────────────────────────────────────────────────
  Future<void> _handlePlugin(String text) async {
    // /plugin list  |  /plugin auto <id> on|off  |  /plugin run <id> k=v k=v
    final rest = text.length > '/plugin'.length
        ? text.substring('/plugin'.length).trim()
        : '';
    _appendUser(text);
    _ctrl.clear();
    if (rest.isEmpty || rest.toLowerCase() == 'list') {
      final buf = StringBuffer(
        '🔌 Plugins (auto-run = runs without asking):\n',
      );
      for (final p in PluginService.all()) {
        final auto = PluginService.autoEnabled(p);
        buf.writeln(
          '• ${p.id} — ${p.title} [${auto ? 'AUTO' : 'ask'}]\n  ${p.description}\n  e.g. ${p.usage}',
        );
      }
      buf.writeln(
        '\nConsent: /plugin auto <id> on|off\nRun now: /plugin run <id> key=value …',
      );
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: buf.toString(),
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      return;
    }
    final low = rest.toLowerCase();
    if (low.startsWith('auto ')) {
      final parts = rest.substring('auto '.length).trim().split(RegExp(r'\s+'));
      if (parts.length < 2) {
        _appendError('Usage: /plugin auto <id> on|off');
        return;
      }
      final plugin = PluginService.byId(parts[0]);
      if (plugin == null) {
        _appendError('Unknown plugin ${parts[0]}. Try /plugin list.');
        return;
      }
      final on = parts[1].toLowerCase() == 'on';
      if (on) {
        final ok = await _confirm(
          'Auto-run "${plugin.title}" without asking?',
          '${plugin.description}\n\nThis lets automations and /tool run it silently. You can turn it off anytime.',
        );
        if (!ok) return;
      }
      await PluginService.setAuto(plugin.id, on);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: on
              ? '✅ ${plugin.title} will now auto-run.'
              : '⏸️ ${plugin.title} will ask before running.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      return;
    }
    if (low.startsWith('run ')) {
      final tail = rest.substring('run '.length).trim();
      final sp = tail.indexOf(' ');
      final id = sp == -1 ? tail : tail.substring(0, sp);
      final argStr = sp == -1 ? '' : tail.substring(sp + 1);
      final plugin = PluginService.byId(id);
      if (plugin == null) {
        _appendError('Unknown plugin $id. Try /plugin list.');
        return;
      }
      final args = <String, String>{};
      for (final m in RegExp(r'(\w+)=("[^"]*"|\S+)').allMatches(argStr)) {
        var v = m.group(2)!;
        if (v.startsWith('"') && v.endsWith('"')) {
          v = v.substring(1, v.length - 1);
        }
        args[m.group(1)!] = v;
      }
      var allowed = PluginService.autoEnabled(plugin);
      if (!allowed) {
        allowed = await _confirm('Run ${plugin.title}?', args.toString());
        if (!allowed) return;
      }
      setState(() => _loading = true);
      try {
        final res = await plugin.run(args);
        _append(
          ChatMessage(
            id: _uuid.v4(),
            conversationId: _current!.id,
            role: 'assistant',
            content: '${res.ok ? '✅' : '❌'} ${plugin.title}: ${res.message}',
            timestamp: DateTime.now(),
            personaId: _personaId,
            generatedImageUrl: plugin.id == 'generate_image' && res.ok
                ? res.message
                : null,
            error: res.ok ? null : res.message,
          ),
        );
      } finally {
        setState(() => _loading = false);
        _persist();
      }
      return;
    }
    _appendError('Usage: /plugin list | auto <id> on|off | run <id> k=v …');
  }

  Future<void> _handleJob(String rest) async {
    // /job <plugin> | key=value … | in 10m|at 21:30|daily 09:00|every 30m
    _appendUser('/job $rest');
    _ctrl.clear();
    final parts = rest.split('|').map((e) => e.trim()).toList();
    if (parts.length < 2) {
      _appendError(
        'Usage: /job <plugin> | key=value … | in 10m|at 21:30|daily 09:00',
      );
      return;
    }
    final plugin = PluginService.byId(parts[0]);
    if (plugin == null) {
      _appendError('Unknown plugin ${parts[0]}. Try /plugin list.');
      return;
    }
    final args = <String, String>{};
    for (final m in RegExp(r'(\w+)=("[^"]*"|\S+)').allMatches(parts[1])) {
      var v = m.group(2)!;
      if (v.startsWith('"') && v.endsWith('"')) {
        v = v.substring(1, v.length - 1);
      }
      args[m.group(1)!] = v;
    }
    final sched = parts.length > 2
        ? JobService.parseSchedule(parts[2])
        : JobService.parseSchedule('in 1m');
    if (sched == null) {
      _appendError(
        'Bad schedule. Use: in 10m | at 21:30 | daily 09:00 | every 30m',
      );
      return;
    }
    var autoOk = PluginService.autoEnabled(plugin);
    if (!autoOk) {
      autoOk = await _confirm(
        'Let "${plugin.title}" run automatically on schedule?',
        'Job: ${parts[1]}\nSchedule: ${parts.length > 2 ? parts[2] : 'soon'}\n\nRuns in background with notifications. Consent can be revoked in Jobs → Plugins.',
      );
      if (!autoOk) return;
      await PluginService.setAuto(plugin.id, true);
    }
    final job = await JobService.create(
      name:
          '${plugin.title} — ${args.values.take(2).join(' ').trim().isEmpty ? parts[0] : args.values.take(2).join(' ')}',
      pluginId: plugin.id,
      args: args,
      schedule: sched[0],
      at: sched[1],
    );
    await BgService.init();
    await NotifyService.ensurePermission();
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'assistant',
        content:
            '⏰ Job scheduled (${job.schedule}): ${plugin.title}\nRuns automatically in background + notifies you. Manage in /jobs.',
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
  }

  Future<void> _handleSkill(String text) async {
    // /skill save <name> | <prompt>   OR   /skill list
    final rest = text.substring('/skill '.length).trim();
    _appendUser(text);
    if (rest.toLowerCase() == 'list') {
      final all = await SkillsService.all();
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: all.isEmpty
              ? 'No skills yet. Save one: /skill save <name> | <prompt>'
              : '🛠️ Skills:\n${all.entries.map((e) => '• /${e.key} — ${e.value.length > 80 ? '${e.value.substring(0, 80)}…' : e.value}').join('\n')}',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }
    if (rest.toLowerCase().startsWith('save ')) {
      final payload = rest.substring('save '.length).trim();
      final sep = payload.indexOf('|');
      if (sep == -1) {
        _appendError('Usage: /skill save <name> | <prompt>');
        _ctrl.clear();
        return;
      }
      final name = payload.substring(0, sep).trim();
      final prompt = payload.substring(sep + 1).trim();
      await SkillsService.save(name, prompt);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: '✅ Skill /$name saved. Use it as /$name <input>.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      _ctrl.clear();
      return;
    }
    _appendError('Usage: /skill list  OR  /skill save <name> | <prompt>');
    _ctrl.clear();
  }

  Future<void> _handleRemind(String rest) async {
    final at = ReminderService.parseWhen(rest);
    if (at == null) {
      _appendUser('/remind $rest');
      _appendError(
        'Usage: /remind in 10m|2h <text>  or  /remind at 21:30 <text>',
      );
      _ctrl.clear();
      return;
    }
    // Strip the "in …"/"at …" prefix to get the message.
    var msg = rest
        .replaceAll(RegExp(r'^(in\s+\d+\s*\w+|at\s+\d{1,2}:\d{2})\s*'), '')
        .trim();
    if (msg.isEmpty) msg = rest;
    final ok = await _confirm('Schedule reminder?', '$msg\n\nAt: $at');
    if (!ok) {
      _ctrl.clear();
      return;
    }
    await ReminderService.schedule(text: msg, at: at);
    _appendUser('/remind $rest');
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'assistant',
        content: '⏰ Reminder set for $at: $msg',
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
    _ctrl.clear();
  }

  Future<void> _handleFileGen(String rest) async {
    // /file <filename> <content...>  (filename needs extension)
    final sp = rest.indexOf(' ');
    if (sp == -1) {
      _appendUser('/file $rest');
      _appendError(
        'Usage: /file notes.txt <content>  or  /file data.csv a,b\\n1,2',
      );
      _ctrl.clear();
      return;
    }
    final filename = rest.substring(0, sp).trim();
    var content = rest.substring(sp + 1);
    content = content.replaceAll(r'\n', '\n');
    _appendUser('/file $rest');
    setState(() => _loading = true);
    try {
      final err = await ExportService.shareTextFile(filename, content);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: err ?? '📁 File $filename ready — share sheet opened.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: err,
        ),
      );
    } catch (e) {
      _appendError('File failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
      _ctrl.clear();
    }
  }

  Future<void> _handleEmail(String rest) async {
    // /email to@example.com Subject here | Body here
    final sp = rest.indexOf(' ');
    if (sp == -1) {
      _appendUser('/email $rest');
      _appendError('Usage: /email to@example.com Subject | Body');
      _ctrl.clear();
      return;
    }
    final to = rest.substring(0, sp).trim();
    final tail = rest.substring(sp + 1).trim();
    final sep = tail.indexOf('|');
    final subject = sep == -1 ? tail : tail.substring(0, sep).trim();
    final body = sep == -1 ? '' : tail.substring(sep + 1).trim();
    _appendUser('/email $rest');
    final ok = await _confirm('Open mail app?', 'To: $to\nSubject: $subject');
    if (!ok) {
      _ctrl.clear();
      return;
    }
    final err = await DeviceActionService.composeEmail(
      to: to,
      subject: subject,
      body: body,
    );
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'assistant',
        content: err ?? '📧 Mail app opened.',
        timestamp: DateTime.now(),
        personaId: _personaId,
        error: err,
      ),
    );
    _ctrl.clear();
  }

  Future<void> _handleCalendar(String rest) async {
    _appendUser('/calendar $rest');
    final ok = await _confirm('Create calendar event?', rest);
    if (!ok) {
      _ctrl.clear();
      return;
    }
    final ics = DeviceActionService.buildIcs(
      title: rest.isEmpty ? 'Mybot event' : rest,
    );
    final err = await ExportService.shareTextFile('event.ics', ics);
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'assistant',
        content: err ?? '📅 event.ics ready — import it into your calendar.',
        timestamp: DateTime.now(),
        personaId: _personaId,
        error: err,
      ),
    );
    _ctrl.clear();
  }

  Future<void> _handleImageEdit(String text) async {
    final lower = text.toLowerCase();
    String kind = 'edit';
    String instruction = text;
    if (lower.startsWith('/edit ')) {
      kind = 'edit';
      instruction = text.substring('/edit '.length).trim();
    } else if (lower.startsWith('/bg ')) {
      kind = 'bg';
      instruction = text.substring('/bg '.length).trim();
    } else if (lower.startsWith('/img2img ')) {
      kind = 'img2img';
      instruction = text.substring('/img2img '.length).trim();
    }
    if (instruction.isEmpty) return;
    _appendUser(text);
    setState(() => _loading = true);
    try {
      final svc = ImageEditService();
      String? baseDesc;
      if (_attachedImage != null) {
        // Describe source image first via vision for better img2img.
        try {
          final bytes = await _attachedImage!.readAsBytes();
          final b64 = base64Encode(bytes);
          final mime = _attachedImage!.mimeType ?? 'image/jpeg';
          final descPayload = _nvidia.buildVisionMessages(
            personaId: _personaId,
            history: [],
            userText:
                'Describe this image in one detailed sentence for editing.',
            imageDataUrl: 'data:$mime;base64,$b64',
          );
          baseDesc = await _nvidia.complete(
            messages: descPayload,
            modelOverride: _activeChatModel(),
            maxTokens: 200,
          );
        } catch (_) {}
      }
      final res = await svc.editResult(
        instruction: instruction,
        baseDescription: kind == 'bg'
            ? '${baseDesc ?? 'subject'} (keep subject intact, new background)'
            : baseDesc,
        kind: kind,
      );
      _attachedImage = null;
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '🎨 Edited image ($kind, model ${res.model}). Saved & attached below.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          generatedImageUrl: res.url,
          localImagePath: res.localPath,
        ),
      );
      await _doneNotify('Image edit ready', instruction);
    } catch (e) {
      _appendError('Image edit failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
      _ctrl.clear();
    }
  }

  Future<void> _handleExport() async {
    _appendUser('/export');
    try {
      final maps = _convs.map((c) => c.toMap()).toList();
      final json = ExportService.exportJson(maps);
      final err = await ExportService.shareTextFile('mybot-export.json', json);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              err ??
              '📦 Export ready — save this file to sync to another device (then /import via file attach).',
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: err,
        ),
      );
    } catch (e) {
      _appendError('Export failed: $e');
    }
    _ctrl.clear();
  }

  // ── Shared helpers ────────────────────────────────────────────────────────
  void _appendUser(String text) {
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
    _ctrl.clear();
  }

  void _appendError(String message) {
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'assistant',
        content: message,
        timestamp: DateTime.now(),
        personaId: _personaId,
        error: message,
      ),
    );
  }

  // ── Real .pptx deck ─────────────────────────────────────────────────────
  Future<void> _handlePptx(String text) async {
    var topic = text;
    for (final p in [
      '/ppt ',
      'make a pptx on ',
      'make pptx on ',
      'make a ppt on ',
      'create a pptx on ',
      'create pptx on ',
      'generate a pptx on ',
      'make slides on ',
      'create slides on ',
      'make a powerpoint on ',
    ]) {
      if (topic.toLowerCase().startsWith(p)) {
        topic = topic.substring(p.length);
        break;
      }
    }
    topic = topic
        .trim()
        .replaceAll(
          RegExp(
            r'^(please\s+)?(make|create|generate|build)\s+(me\s+)?(a\s+|an\s+)?(pptx?|powerpoint|slides?|presentation)(\s+(on|about|for))?\s*',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (topic.isEmpty) {
      _appendError('Tell me the topic — e.g. "make a pptx on photosynthesis".');
      _ctrl.clear();
      return;
    }
    _appendUser(text);
    _ctrl.clear();
    setState(() => _loading = true);
    try {
      final outline = await _nvidia.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'You design slide decks. Reply in EXACTLY this format, 4-8 slides:\n'
                'SLIDE: <title>\n- <bullet>\n- <bullet>\n'
                '(blank line between slides). Short titles, 3-5 crisp bullets each. No other text.',
          },
          {'role': 'user', 'content': 'Slide deck on:\n\n$topic'},
        ],
        modelOverride: _activeChatModel(),
        maxTokens: 2048,
      );
      var slides = PptxService.parseSlides(outline);
      if (slides.isEmpty) {
        slides = [
          PptxSlide(
            title: topic,
            bullets: [
              outline.length > 400 ? '${outline.substring(0, 400)}…' : outline,
            ],
          ),
        ];
      }
      final bytes = PptxService.build(topic, slides);
      final safe = topic.replaceAll(RegExp(r'[^a-zA-Z0-9_\- ]'), '').trim();
      final name =
          '${safe.isEmpty ? 'deck' : safe.replaceAll(RegExp(r'\s+'), '_')}.pptx';
      final path = await ExportService.saveBytesFile(name, bytes);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '📊 PPTX ready (${slides.length} slides): $topic — opening preview. Share from the preview bar.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      await _doneNotify('PPTX ready', topic);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              PreviewScreen.pptx(title: topic, filePath: path, slides: slides),
        ),
      );
    } catch (e) {
      _appendError('PPTX failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  // ── Real single-file HTML page ────────────────────────────────────────────
  Future<void> _handleHtmlFile(String text) async {
    var topic = text;
    if (topic.toLowerCase().startsWith('/html ')) {
      topic = topic.substring('/html '.length);
    }
    topic = topic.trim();
    if (topic.isEmpty) {
      _appendError(
        'Tell me what to build — e.g. "make an html page for my shop".',
      );
      _ctrl.clear();
      return;
    }
    _appendUser(text);
    _ctrl.clear();
    setState(() => _loading = true);
    try {
      final html = await _nvidia.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'You are a front-end developer. Output ONE complete self-contained HTML file '
                '(inline <style>, inline <script>, no external URLs except images). '
                'No markdown fences, no explanation — raw HTML only.',
          },
          {'role': 'user', 'content': topic},
        ],
        modelOverride: nvidiaCoderModel,
        maxTokens: 4096,
      );
      final clean = html.replaceAll('```html', '').replaceAll('```', '').trim();
      final path = await ExportService.saveTextFile('page.html', clean);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '🌐 HTML page built — opening live preview. Everything works right now, no setup. Share from the preview bar.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      await _doneNotify('Web page ready', topic);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen.html(
            title: topic.length > 42 ? '${topic.substring(0, 42)}…' : topic,
            filePath: path,
            html: clean,
          ),
        ),
      );
    } catch (e) {
      _appendError('HTML build failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  // ── Real CSV spreadsheet ──────────────────────────────────────────────────
  Future<void> _handleSheet(String text) async {
    var topic = text;
    if (topic.toLowerCase().startsWith('/sheet ')) {
      topic = topic.substring('/sheet '.length);
    }
    topic = topic.trim();
    if (topic.isEmpty) {
      _appendError(
        'Tell me what table to build — e.g. "make an excel sheet of monthly expenses".',
      );
      _ctrl.clear();
      return;
    }
    _appendUser(text);
    _ctrl.clear();
    setState(() => _loading = true);
    try {
      final csv = await _nvidia.complete(
        messages: [
          {
            'role': 'system',
            'content':
                'Output ONLY valid CSV (comma-separated, first row = headers). '
                'No fences, no explanation — raw CSV only.',
          },
          {'role': 'user', 'content': topic},
        ],
        modelOverride: _activeChatModel(),
        maxTokens: 2048,
      );
      final clean = csv.replaceAll('```csv', '').replaceAll('```', '').trim();
      final path = await ExportService.saveTextFile('sheet.csv', clean);
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              '📗 Spreadsheet ready (CSV — opens in Excel/Sheets) — opening preview. Share from the preview bar.',
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      await _doneNotify('Spreadsheet ready', topic);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen.csv(
            title: topic.length > 42 ? '${topic.substring(0, 42)}…' : topic,
            filePath: path,
            rows: parseCsvRows(clean),
          ),
        ),
      );
    } catch (e) {
      _appendError('Spreadsheet failed: $e');
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<void> _handleImageGen(
    String text, {
    String? userMessageText,
    String? model,
    String? size,
    bool? enhance,
    String? negativePrompt,
  }) async {
    final prompt = userMessageText != null
        ? text.trim()
        : (ImageEditService.extractPrompt(text) ?? text).trim();
    if (prompt.isEmpty) return;
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'user',
        content: userMessageText ?? text,
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
    _ctrl.clear();
    setState(() => _loading = true);
    try {
      final res = await _pollinations.generateImage(
        prompt: prompt,
        model: model,
        size: size,
        enhance: enhance,
        negativePrompt: negativePrompt,
      );
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content:
              'Generated image via Pollinations AI (${res.model} • ${res.width}×${res.height}) for: "$prompt".',
          timestamp: DateTime.now(),
          personaId: _personaId,
          generatedImageUrl: res.url,
          localImagePath: res.localPath,
        ),
      );
      await _doneNotify('Image ready', prompt);
    } catch (e) {
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: 'Image generation failed.',
          timestamp: DateTime.now(),
          personaId: _personaId,
          error: e.toString(),
        ),
      );
    } finally {
      setState(() => _loading = false);
      _persist();
    }
  }

  Future<void> _handlePdfCommand(String text) async {
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: _current!.id,
        role: 'user',
        content: text,
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
    _ctrl.clear();
    final conv = _current!;
    final lastAssistant = conv.messages.lastWhere(
      (m) => m.role == 'assistant' && !m.hasError,
      orElse: () => ChatMessage(
        id: '',
        conversationId: conv.id,
        role: 'assistant',
        content: '',
        timestamp: DateTime.now(),
        personaId: _personaId,
      ),
    );
    final err = lastAssistant.content.isNotEmpty
        ? await PdfService.shareConversation(conv)
        : await PdfService.shareNotes('Mybot notes', [
            'Topic',
            text,
          ], filename: '${conv.title}_notes.pdf');
    _append(
      ChatMessage(
        id: _uuid.v4(),
        conversationId: conv.id,
        role: 'assistant',
        content: err ?? 'Opened the PDF preview/share sheet.',
        timestamp: DateTime.now(),
        personaId: _personaId,
        error: err,
      ),
    );
  }

  Future<void> _onMic() async {
    if (!StorageService.setting('voiceEnabled', true)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voice is disabled in Settings.')),
        );
      }
      return;
    }
    if (_listening) {
      await _voice.stt.stop();
      setState(() => _listening = false);
      return;
    }
    final ok = await _voice.initSpeech();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Speech recognition unavailable.')),
        );
      }
      return;
    }
    _voice.stt.statusListener = (status) {
      if ((status == 'done' || status == 'notListening') &&
          mounted &&
          _listening) {
        setState(() => _listening = false);
      }
    };
    _voice.stt.errorListener = (err) {
      if (mounted) {
        setState(() => _listening = false);
      }
    };
    setState(() => _listening = true);
    try {
      await _voice.stt.listen(
        onResult: (r) {
          _ctrl.text = r.recognizedWords;
          if (r.finalResult) {
            if (mounted) setState(() => _listening = false);
            // Hands-free: auto-send when speech ends.
            if (_handsFree && _ctrl.text.trim().isNotEmpty && !_loading) {
              _send();
            }
          }
        },
      );
    } catch (_) {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _onAttach() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text('Generate image (Pollinations AI)'),
              subtitle: Text(
                'Model: ${PollinationsService.configuredModel()} • ${PollinationsService.configuredSize()}',
              ),
              onTap: () => Navigator.pop(context, 'pollinations'),
            ),
            ListTile(
              leading: const Icon(Icons.photo),
              title: const Text('Photo / screenshot (gallery)'),
              subtitle: const Text(
                'vision: inkling-2-small, minimax-m3.1-flash, step-5-preview',
              ),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Live camera photo'),
              subtitle: const Text('live vision for voice+vision chat'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('Any file (model-gated)'),
              subtitle: const Text(
                'img, pdf, html, js, css, zip, ppt, xls, mp3… video blocked (no model)',
              ),
              onTap: () => Navigator.pop(context, 'file'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'pollinations') {
      await _openPollinationsSheet();
      return;
    }
    if (choice == 'gallery' || choice == 'camera') {
      final src = choice == 'camera' ? ImageSource.camera : ImageSource.gallery;
      try {
        final img = await ImagePicker().pickImage(source: src);
        if (img != null) {
          setState(() {
            _attachedImage = img;
            _attachedFile = null;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Image attached (${img.path.split(Platform.pathSeparator).last}). Live-camera ready for voice+vision.',
                ),
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Camera/gallery failed: $e')));
        }
      }
    } else if (choice == 'file') {
      await _pickGenericFile();
    }
  }

  Future<void> _openPollinationsSheet() async {
    final promptCtrl = TextEditingController(text: _ctrl.text.trim());
    final negCtrl = TextEditingController();
    var model = PollinationsService.configuredModel();
    var size = PollinationsService.configuredSize();
    var enhance = PollinationsService.configuredEnhance();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Generate Image — Pollinations AI',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: promptCtrl,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Prompt',
                    hintText: 'e.g. Cyberpunk neon street in heavy rain',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: negCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Negative prompt (optional)',
                    hintText: 'e.g. blurry, watermark, distorted',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue:
                      PollinationsService.availableModels.containsKey(model)
                      ? model
                      : pollinationsDefaultModel,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Model'),
                  items: [
                    for (final e
                        in PollinationsService.availableModels.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setSheetState(
                    () => model = v ?? pollinationsDefaultModel,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in PollinationsService.availableSizes.entries)
                      ChoiceChip(
                        label: Text(e.key),
                        selected: size == e.key,
                        onSelected: (_) => setSheetState(() => size = e.key),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enhance prompt'),
                  value: enhance,
                  onChanged: (v) => setSheetState(() => enhance = v),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () {
                    if (promptCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx, true);
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Generate Image'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (submitted == true && promptCtrl.text.trim().isNotEmpty) {
      final prompt = promptCtrl.text.trim();
      final neg = negCtrl.text.trim();
      await _handleImageGen(
        prompt,
        userMessageText: '/image $prompt',
        model: model,
        size: size,
        enhance: enhance,
        negativePrompt: neg.isEmpty ? null : neg,
      );
    }
    promptCtrl.dispose();
    negCtrl.dispose();
  }

  Future<void> _pickGenericFile() async {
    // Dependency-free picker: use a path prompt + try common locations.
    // For full file browsing, `file_picker` can be added later; this keeps
    // the build stable while enabling PDF/code/csv/audio analysis + import.
    final ctrl = TextEditingController();
    final path = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Attach file'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter full file path (e.g. /storage/emulated/0/Download/notes.pdf). '
              'Supported: img, pdf, html, js, css, zip, ppt, xls, mp3 + code. '
              'Video is blocked (no video model). Or paste text directly.',
              style: TextStyle(fontSize: 12),
            ),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(hintText: '/path/to/file.pdf'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Attach'),
          ),
        ],
      ),
    );
    if (path == null || path.isEmpty) return;
    final f = File(path);
    if (!await f.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File not found. Check the path.')),
        );
      }
      return;
    }
    // Auto-import sync payloads.
    if (path.toLowerCase().endsWith('.json')) {
      try {
        final raw = await f.readAsString();
        final parsed = ExportService.parseImport(raw);
        if (parsed.isNotEmpty) {
          for (final c in parsed) {
            final convId = _uuid.v4();
            final conv = Conversation(
              id: convId,
              title: (c['title'] ?? 'Imported').toString(),
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
              personaId: (c['personaId'] ?? 'study').toString(),
              messages: ((c['messages'] as List?) ?? []).map((m) {
                final mm = Map<String, dynamic>.from(m as Map);
                final role = mm['role']?.toString() == 'assistant'
                    ? 'assistant'
                    : 'user';
                return ChatMessage(
                  id: _uuid.v4(),
                  conversationId: convId,
                  role: role,
                  content: (mm['content'] ?? '').toString(),
                  timestamp: DateTime.now(),
                  personaId: 'study',
                );
              }).toList(),
            );
            StorageService.saveConversation(conv);
          }
          setState(() => _convs = StorageService.loadConversations());
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Imported ${parsed.length} conversation(s) — cross-device sync + context transfer done.',
                ),
              ),
            );
          }
          return;
        }
      } catch (_) {}
    }
    // Model-gated: only attach when we have a model (req 6).
    final gate = FileIntakeService.describe(path);
    if (!FileIntakeService.isSupported(path)) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(gate)));
      }
      // Still record the attempt as a message so the user learns why.
      _appendUser('Attach ${path.split(Platform.pathSeparator).last}');
      _append(
        ChatMessage(
          id: _uuid.v4(),
          conversationId: _current!.id,
          role: 'assistant',
          content: gate,
          timestamp: DateTime.now(),
          personaId: _personaId,
        ),
      );
      return;
    }
    setState(() {
      _attachedFile = f;
      _attachedImage = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'File attached (${path.split(Platform.pathSeparator).last}). $gate. It will be analyzed with your next message.',
          ),
        ),
      );
    }
  }

  Future<void> _onSpeak(ChatMessage m) async {
    if (_speakingId == m.id) {
      await _voice.stop();
      setState(() => _speakingId = null);
    } else {
      setState(() => _speakingId = m.id);
      await _voice.speak(m.content);
      if (mounted) setState(() => _speakingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conv = _current;
    final persona = personaById(_personaId);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: Navigator.canPop(context) ? 88 : 56,
        leading: Navigator.canPop(context)
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                  ),
                  Builder(
                    builder: (ctx) => IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 40,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.menu_rounded),
                      tooltip: 'Open sidebar',
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                    ),
                  ),
                ],
              )
            : Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: 'Open sidebar',
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
        title: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _showPersonaSwitcher,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: persona.color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(persona.icon, size: 13, color: Colors.white),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    persona.name,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.keyboard_arrow_down, size: 16),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.desktop_windows_outlined),
            tooltip: 'Open diagram view',
            onPressed: () async {
              if (conv != null && conv.messages.isNotEmpty) {
                final safeTitle = conv.title.replaceAll(RegExp(r'["\[\]]'), '');
                final html = PdfService.flowchartHtml(
                  conv.title,
                  'flowchart TD\nA["$safeTitle"]-->B["Chat (${conv.messages.length} msgs)"]',
                );
                final htmlPath = await ExportService.saveTextFile(
                  'chat_view.html',
                  html,
                );
                if (!context.mounted) return;
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PreviewScreen.html(
                      title: conv.title,
                      filePath: htmlPath,
                      html: html,
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _newChat(),
            tooltip: 'New chat',
          ),
          IconButton(
            icon: const Icon(Icons.brightness_6),
            onPressed: widget.onThemeToggle,
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'regenerate') {
                final lastUser = conv?.messages.lastWhere(
                  (m) => m.isUser,
                  orElse: () => ChatMessage(
                    id: '',
                    conversationId: '',
                    role: 'user',
                    content: '',
                    timestamp: DateTime.now(),
                    personaId: _personaId,
                  ),
                );
                if (lastUser != null && lastUser.content.isNotEmpty) {
                  await _send(overrideText: lastUser.content, isRetry: true);
                }
              } else if (v == 'clear') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Clear conversation?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                );
                if (ok == true && conv != null) {
                  setState(() {
                    conv.messages.clear();
                  });
                  _persist();
                }
              } else if (v == 'delete_chat') {
                if (conv == null) return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete this chat?'),
                    content: Text(
                      'Delete "${conv.title}" (${conv.messages.length} messages)? This cannot be undone.',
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
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await StorageService.deleteConversation(conv.id);
                  _convs.removeWhere((x) => x.id == conv.id);
                  if (_convs.isEmpty) {
                    _newChat();
                  } else {
                    setState(() {
                      _current = _convs.first;
                      _personaId = _current!.personaId;
                    });
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Chat deleted.')),
                    );
                  }
                }
              } else if (v == 'export') {
                if (conv != null) {
                  await PdfService.shareConversation(conv);
                }
              } else if (v == 'settings') {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                setState(() {
                  _handsFree = StorageService.setting('handsFree', _handsFree);
                  final savedModel = StorageService.setting(
                    'nvidiaModel',
                    '',
                  ).trim();
                  _selectedChatModel =
                      savedModel.isNotEmpty &&
                          backendChatModels.contains(savedModel)
                      ? savedModel
                      : null;
                });
              } else if (v == 'signout') {
                await StorageService.setUnlocked(false);
                widget.onSignOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'regenerate',
                child: Text('Regenerate last'),
              ),
              PopupMenuItem(value: 'clear', child: Text('Clear messages')),
              PopupMenuItem(
                value: 'delete_chat',
                child: Text(
                  'Delete chat',
                  style: TextStyle(color: Colors.redAccent),
                ),
              ),
              PopupMenuItem(value: 'export', child: Text('Export PDF')),
              PopupMenuItem(value: 'settings', child: Text('Settings')),
              PopupMenuItem(value: 'signout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      drawer: MybotDrawer(
        conversations: _convs,
        currentConversationId: _current?.id,
        activePersonaId: _personaId,
        onNewChat: () => _newChat(),
        onSelectPersona: (id) {
          _newChat(personaId: id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('New ${personaById(id).name} tab opened.')),
          );
        },
        onSelectConversation: (c) {
          setState(() {
            _current = c;
            _personaId = c.personaId;
          });
        },
        onDeleteConversation: (c) {
          _convs.removeWhere((x) => x.id == c.id);
          if (_current?.id == c.id) {
            if (_convs.isEmpty) {
              _newChat();
            } else {
              setState(() {
                _current = _convs.first;
                _personaId = _current!.personaId;
              });
            }
          } else {
            setState(() {});
          }
        },
        onGenerateImage: _openPollinationsSheet,
        onThemeToggle: widget.onThemeToggle,
        onSignOut: widget.onSignOut,
        onDataChanged: () {
          setState(() {
            _convs = StorageService.loadConversations();
            _handsFree = StorageService.setting('handsFree', _handsFree);
          });
        },
      ),
      body: Column(
        children: [
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          if (!_dismissedKeyBanner && !_nvidia.hasGatewayKey)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.vpn_key_outlined,
                    size: 18,
                    color: Colors.amber,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Gateway API key not set — Render backend returns HTTP 401 without a key.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _promptGatewayKey(),
                    child: const Text('Set Key'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    tooltip: 'Dismiss',
                    onPressed: () => setState(() => _dismissedKeyBanner = true),
                  ),
                ],
              ),
            ),
          Expanded(
            child: conv == null || (conv.messages.isEmpty && !_loading)
                ? _emptyState(persona)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: conv.messages.length + (_loading ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= conv.messages.length) {
                        return const ThinkingBubble();
                      }
                      final m = conv.messages[i];
                      return MessageBubble(
                        message: m,
                        speaking: _speakingId == m.id,
                        onCopy: () {
                          Clipboard.setData(ClipboardData(text: m.content));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Copied')),
                          );
                        },
                        onSaveToProject: m.isUser
                            ? null
                            : () => _saveMessageToProject(m),
                        onRetry: m.hasError
                            ? () {
                                final prev = conv.messages.lastWhere(
                                  (x) => x.isUser,
                                  orElse: () => m,
                                );
                                _send(
                                  overrideText: prev.isUser
                                      ? prev.content
                                      : _ctrl.text,
                                  isRetry: true,
                                );
                              }
                            : null,
                        onConfigureGatewayKey:
                            m.hasError && (m.error ?? '').contains('401')
                            ? () {
                                final prev = conv.messages.lastWhere(
                                  (x) => x.isUser,
                                  orElse: () => m,
                                );
                                _promptGatewayKey(
                                  retryPrompt: prev.isUser ? prev.content : null,
                                );
                              }
                            : null,
                        onSpeak: m.isUser ? null : () => _onSpeak(m),
                        onDelete: () {
                          setState(() {
                            conv.messages.removeWhere((x) => x.id == m.id);
                            conv.updatedAt = DateTime.now();
                          });
                          _persist();
                        },
                      );
                    },
                  ),
          ),
          if (_attachedImage != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              alignment: Alignment.centerLeft,
              child: Chip(
                label: const Text('Image attached (camera/gallery)'),
                onDeleted: () => setState(() => _attachedImage = null),
              ),
            ),
          if (_attachedFile != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              alignment: Alignment.centerLeft,
              child: Chip(
                label: Text(
                  'File: ${_attachedFile!.path.split(Platform.pathSeparator).last}',
                ),
                onDeleted: () => setState(() => _attachedFile = null),
              ),
            ),
          if (_followUps.isNotEmpty)
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final q in _followUps)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(q, style: const TextStyle(fontSize: 12)),
                        onPressed: () {
                          _ctrl.text = q;
                          _send();
                        },
                      ),
                    ),
                ],
              ),
            ),
          // Model switcher + hands-free toggle row.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _showModelPicker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.memory,
                          size: 14,
                          color: Theme.of(context).colorScheme.secondary,
                        ),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 145),
                          child: Text(
                            _shortModelLabel(_activeChatModel()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(Icons.keyboard_arrow_down, size: 15),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.hearing,
                  size: 15,
                  color: Theme.of(context).colorScheme.secondary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Hands-free',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
                Switch(
                  value: _handsFree,
                  onChanged: (v) async {
                    setState(() => _handsFree = v);
                    await StorageService.setSetting('handsFree', v);
                    if (v) {
                      await _voice.initSpeech();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Hands-free ON: speak, auto-send, auto-read. Attach camera photo for live vision.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          MessageComposer(
            controller: _ctrl,
            loading: _loading,
            listening: _listening,
            personaName: persona.name,
            onSend: () => _send(),
            onMic: _onMic,
            onAttach: _onAttach,
            onImageGen: _openPollinationsSheet,
          ),
        ],
      ),
    );
  }

  Future<void> _showPersonaSwitcher() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          children: [
            const Text(
              'Switch Agent (Opens New Tab)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final p in personas)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: p.color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(p.icon, color: Colors.white, size: 20),
                ),
                title: Text(
                  p.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(p.tagline, maxLines: 1),
                trailing: p.id == _personaId
                    ? Icon(Icons.check_circle, color: p.color)
                    : const Icon(Icons.add_circle_outline, size: 20),
                onTap: () {
                  Navigator.pop(ctx);
                  _newChat(personaId: p.id);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(AgentPersona persona) {
    final prompts = _suggestions(persona.id);
    final cs = Theme.of(context).colorScheme;
    const quickCmds = [
      '/image ',
      '/deep ',
      '/ppt ',
      '/html ',
      '/sheet ',
      '/flowchart ',
      '/report ',
      '/translate ',
    ];
    return Stack(
      children: [
        const Positioned.fill(
          child: IgnorePointer(child: GrokBlobs(opacity: 0.08)),
        ),
        ListView(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: persona.color.withValues(alpha: 0.35),
                    width: 2,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/icon.png',
                    width: 68,
                    height: 68,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: persona.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(persona.icon, color: persona.color, size: 17),
                    const SizedBox(width: 6),
                    Text(
                      persona.name,
                      style: TextStyle(
                        color: persona.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                'Ask ${persona.name}',
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                persona.tagline,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.secondary, fontSize: 13.5),
              ),
            ),
            const SizedBox(height: 20),
            for (final s in prompts)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    s,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_forward_rounded,
                    size: 18,
                    color: cs.secondary,
                  ),
                  onTap: () {
                    _ctrl.text = s;
                    _send();
                  },
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'QUICK COMMANDS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: cs.secondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cmd in quickCmds)
                  ActionChip(
                    label: Text(
                      cmd.trim(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () {
                      _ctrl.text = cmd;
                      _ctrl.selection = TextSelection.collapsed(
                        offset: cmd.length,
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Tip: Tap ✨ below for Pollinations AI Image Studio, or use /edit /bg /img2img /search /news /x /factcheck /multi /plan /tool /remember /remind /email /calendar.',
              style: TextStyle(fontSize: 11.5, color: cs.secondary),
            ),
          ],
        ),
      ],
    );
  }

  List<String> _suggestions(String personaId) {
    switch (personaId) {
      case 'study':
        return [
          '/flashcard Class 9 Chapter 1 Motion — laws and formulas',
          '/explain photosynthesis step by step',
          '/deep evidence on phone screen time and sleep quality',
          '/math Solve: x² - 5x + 6 = 0 step by step',
        ];
      case 'coder':
        return [
          '/flowchart Flutter widget lifecycle',
          '/plan build a notes app MVP',
          'Debug this Flutter error: setState called after dispose',
          '/file app.dart void main() => runApp(MyApp());',
        ];
      case 'researcher':
        return [
          '/deep latest Flutter stable release 2026',
          '/news AI models this week',
          '/factcheck drinking 8 glasses of water daily',
          '/x Flutter 2026 reactions',
        ];
      case 'business':
        return [
          '/report MVP roadmap for a study-notes SaaS app',
          '/multi should I launch a tiffin service in 2026?',
          '/email investor@example.com Pitch | We hit 10k users',
        ];
      case 'writer':
        return [
          '/write a leave application for school',
          '/rewrite this paragraph to sound professional',
          '/summarize paste your long document here',
        ];
      case 'translator':
        return [
          '/translate Hindi How are you today?',
          '/translate Gujarati Good morning, have a nice day',
          '/translate French Hello, how can I help you?',
        ];
      case 'creative':
        return [
          '/image cyberpunk neon city in rain',
          '/joke a programmer and a teacher',
          '/humor explain monsoon in dramatic style',
          '/write a funny birthday wish',
        ];
      case 'device':
        return [
          'Turn on hotspot',
          'Rename my device to Pixel Pro',
          'Battery percentage',
          'Turn on flashlight',
        ];
      default:
        return [
          '/deep latest AI models',
          '/news technology today',
          '/translate Hindi hello',
        ];
    }
  }
}
