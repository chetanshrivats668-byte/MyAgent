import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mybot/models/agent_persona.dart';
import 'package:mybot/models/chat_message.dart';
import 'package:mybot/models/conversation.dart';
import 'package:mybot/config/api_config.dart';
import 'package:mybot/models/project.dart';
import 'package:mybot/services/deep_research_service.dart';
import 'package:mybot/services/device_action_service.dart';
import 'package:mybot/services/device_control_service.dart';
import 'package:mybot/widgets/code_block.dart';
import 'package:mybot/widgets/image_gen_animation.dart';
import 'package:mybot/widgets/thinking_bubble.dart';
import 'package:mybot/screens/preview_screen.dart';
import 'package:mybot/services/export_service.dart';
import 'package:mybot/services/file_intake_service.dart';
import 'package:mybot/services/nvidia_service.dart';
import 'package:mybot/services/app_state.dart';
import 'package:mybot/services/job_service.dart';
import 'package:mybot/services/plugin_service.dart';
import 'package:mybot/services/pollinations_service.dart';
import 'package:mybot/services/pptx_service.dart';
import 'package:mybot/services/image_edit_service.dart';
import 'package:mybot/services/reminder_service.dart';
import 'package:mybot/services/tool_router_service.dart';
import 'package:mybot/services/voice_service.dart';
import 'package:mybot/services/web_search_service.dart';

void main() {
  test('access code validation', () {
    expect(isValidAccessCode('Omnix@2026'), true);
    expect(isValidAccessCode('wrong'), false);
  });

  test('natural human-like voice in every persona', () {
    for (final p in personas) {
      expect(
        p.systemPrompt.contains('Smart mind. Natural conversations.'),
        true,
        reason: '${p.id} missing voice',
      );
      expect(
        p.systemPrompt.contains('HONESTY FIRST'),
        true,
        reason: '${p.id} missing honesty',
      );
      expect(
        p.systemPrompt.contains('EMOJI'),
        true,
        reason: '${p.id} missing emoji',
      );
      expect(
        p.systemPrompt.contains('Never hedge'),
        false,
        reason: '${p.id} still bluffs',
      );
    }
  });

  test('personas count and switching', () {
    expect(personas.length >= 8, true);
    expect(personaById('coder').name, 'Coder');
    expect(personaById('writer').name, 'Writer');
    expect(personaById('translator').name, 'Translator');
    expect(personaById('creative').name, 'Creative');
    expect(personaById('unknown').id, 'study');
  });

  test('nvidia body + parse', () {
    final svc = NvidiaService(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    final msgs = svc.buildMessages(
      personaId: 'study',
      history: [],
      userText: 'hi',
    );
    expect(msgs.first['role'], 'system');
    expect(msgs.last['content'].toString().contains('hi'), true);
    final body = svc.buildBody(msgs);
    expect(body['model'], isNotEmpty);

    const sample = '{"choices":[{"message":{"content":"hello"}}]}';
    expect(NvidiaService.parseContent(sample), 'hello');
    expect(
      () => NvidiaService.parseContent('{"choices":[]}'),
      throwsA(isA<NvidiaException>()),
    );
  });

  test('nvidia 401/404 mapping', () async {
    final svc401 = NvidiaService(
      client: MockClient((_) async => http.Response('{"detail":"bad"}', 401)),
    );
    try {
      await svc401.complete(
        messages: [
          {'role': 'user', 'content': 'hi'},
        ],
      );
      fail('should throw');
    } catch (e) {
      expect(e.toString().contains('401'), true);
    }
  });

  test('search trigger + query', () {
    expect(shouldSearch('/search latest flutter'), true);
    expect(shouldSearch('latest AI models today'), true);
    expect(shouldSearch('2+2?'), false);
    expect(buildQuery('/search hello'), 'hello');
  });

  test('ddg instant parse', () {
    final r = DuckDuckGoProvider.parseInstantAnswerForTest({
      'Heading': 'Flutter',
      'AbstractURL': 'https://en.wikipedia.org/wiki/Flutter',
      'AbstractText': 'SDK',
    });
    expect(r.length, 1);
    expect(r.first.domain.contains('wikipedia'), true);
  });

  test('citation persistence', () {
    final m = ChatMessage(
      id: '1',
      conversationId: 'c',
      role: 'assistant',
      content: 'hi',
      timestamp: DateTime.utc(2026, 1, 1),
      personaId: 'study',
      sources: const [],
    );
    final c = Conversation(
      id: 'c',
      title: 't',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      personaId: 'study',
      messages: [m],
    );
    final back = Conversation.fromMap(
      jsonDecode(jsonEncode(c.toMap())) as Map<String, dynamic>,
    );
    expect(back.messages.length, 1);
    expect(back.personaId, 'study');
  });

  test('device control parsing', () {
    expect(
      DeviceControlService.parseRename('rename my device to Pixel Pro'),
      'Pixel Pro',
    );
    expect(
      DeviceControlService.parseRename('change bluetooth name to X1'),
      'X1',
    );
    expect(DeviceControlService.parseRename('hello there'), null);
    expect(DeviceControlService.parseHotspot('turn on hotspot'), true);
    expect(DeviceControlService.parseHotspot('hotspot off please'), false);
    expect(DeviceControlService.parseHotspot('hello there'), null);
    expect(DeviceControlService.parseInternet('wifi status'), 'status');
    expect(DeviceControlService.parseInternet('turn off wifi'), 'panel');
    expect(DeviceControlService.parseInternet('am i online?'), 'status');
    expect(DeviceControlService.parseInternet('hello there'), null);
    expect(DeviceControlService.parseFlashlight('turn on flashlight'), true);
    expect(DeviceControlService.parseFlashlight('torch off'), false);
    expect(DeviceControlService.parseFlashlight('hello there'), null);
    expect(DeviceControlService.parseBattery('battery percentage'), true);
    expect(DeviceControlService.parseBattery('hello there'), false);
    expect(DeviceControlService.parseDeviceInfo('phone model'), true);
    expect(DeviceControlService.parseDeviceInfo('rename my device'), false);
  });

  test('device actions', () {
    expect(
      DeviceActionService.normalizeNumber('+91 98765 43210'),
      '+919876543210',
    );
    expect(DeviceActionService.normalizeNumber('123'), null);
    expect(DeviceActionService.parse('Open dialer')!.openDialerOnly, true);
    expect(
      DeviceActionService.parse('Call 9876543210')!.phoneNumber,
      '9876543210',
    );
    expect(DeviceActionService.parse('hello'), null);
    // Contact-name calling (req 9).
    expect(DeviceActionService.parse('Call mom')!.contactQuery, 'mom');
    expect(
      DeviceActionService.parse('Phone Rahul Sharma')!.contactQuery,
      'Rahul Sharma',
    );
  });

  test('universal files gated by model (req 6)', () {
    expect(FileIntakeService.isSupported('a.png'), true);
    expect(FileIntakeService.isSupported('a.pdf'), true);
    expect(FileIntakeService.isSupported('a.html'), true);
    expect(FileIntakeService.isSupported('a.js'), true);
    expect(FileIntakeService.isSupported('a.css'), true);
    expect(FileIntakeService.isSupported('a.zip'), true);
    expect(FileIntakeService.isSupported('a.pptx'), true);
    expect(FileIntakeService.isSupported('a.xlsx'), true);
    expect(FileIntakeService.isSupported('a.mp3'), true);
    expect(FileIntakeService.isSupported('a.dart'), true);
    expect(FileIntakeService.isVideo('clip.mp4'), true);
    expect(FileIntakeService.isSupported('clip.mp4'), false);
    expect(FileIntakeService.modelFor('clip.mp4'), null);
    expect(FileIntakeService.modelFor('a.zip')!.isNotEmpty, true);
  });

  test('plugin registry: ids unique, email locked down', () {
    final all = PluginService.all();
    final ids = all.map((p) => p.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final p in all) {
      expect(p.usage.contains(p.id), true, reason: p.id);
      expect(p.description.isNotEmpty, true);
    }
    // Side-effect plugins must NOT auto-run by default.
    expect(PluginService.byId('send_email')!.autoByDefault, false);
    expect(PluginService.byId('open_dialer')!.autoByDefault, false);
    expect(PluginService.byId('device_rename')!.autoByDefault, false);
    expect(PluginService.byId('hotspot')!.autoByDefault, false);
    expect(PluginService.byId('flashlight')!.autoByDefault, false);
    expect(PluginService.byId('web_search')!.autoByDefault, true);
    expect(PluginService.byId('internet_status')!.autoByDefault, true);
    expect(PluginService.byId('battery')!.autoByDefault, true);
    expect(PluginService.byId('web_search')!.autoByDefault, true);
    expect(PluginService.byId('build_pptx')!.autoByDefault, true);
    expect(PluginService.byId('nope'), null);
    expect(PluginService.describeForLLM().contains('send_email'), true);
  });

  test('job schedule parsing', () {
    expect(JobService.parseSchedule('daily 09:00')![0], 'daily');
    expect(JobService.parseSchedule('every 30m'), ['interval', '30']);
    expect(JobService.parseSchedule('every 2h'), ['interval', '120']);
    expect(JobService.parseSchedule('in 10m')![0], 'once');
    expect(JobService.parseSchedule('at 23:59')![0], 'once');
    expect(JobService.parseSchedule('someday maybe'), null);
  });

  test('pptx slides parse + valid zip output', () {
    const raw =
        'SLIDE: Intro\n- point one\n- point two\n\n'
        'SLIDE: End\n- done\n';
    final slides = PptxService.parseSlides(raw);
    expect(slides.length, 2);
    expect(slides.first.title, 'Intro');
    expect(slides.first.bullets.length, 2);
    final bytes = PptxService.build('Demo deck', slides);
    // ZIP magic + parseable archive with slide parts.
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = archive.map((f) => f.name).toSet();
    expect(names.contains('ppt/slides/slide1.xml'), true);
    expect(names.contains('ppt/slides/slide2.xml'), true);
    expect(names.contains('ppt/presentation.xml'), true);
    final slide1 = archive.firstWhere((f) => f.name == 'ppt/slides/slide1.xml');
    final xml = utf8.decode(slide1.content as List<int>);
    expect(xml.contains('Intro'), true);
    expect(xml.contains('point one'), true);
  });

  test('image prompt extractor misses file requests', () {
    expect(ImageEditService.extractPrompt('make an image of a cat'), 'a cat');
    expect(
      ImageEditService.extractPrompt('Draw me a robot logo'),
      'a robot logo',
    );
    expect(ImageEditService.extractPrompt('/image sunset'), 'sunset');
    expect(ImageEditService.extractPrompt('/imagine neon city'), 'neon city');
    expect(ImageEditService.extractPrompt('imagine a flying car'), 'a flying car');
    expect(ImageEditService.extractPrompt('pollinations cyber cat'), 'cyber cat');
    expect(ImageEditService.extractPrompt('make a pptx on cats'), null);
    expect(ImageEditService.extractPrompt('make an html page'), null);
    expect(ImageEditService.extractPrompt('hello there'), null);
  });

  test('csv rows parse incl. quotes', () {
    final rows = parseCsvRows('a,b,c\n1,"x,y",3\n"q""q",2,');
    expect(rows.length, 3);
    expect(rows[0], ['a', 'b', 'c']);
    expect(rows[1], ['1', 'x,y', '3']);
    expect(rows[2], ['q"q', '2', '']);
    expect(parseCsvRows('  \n'), isEmpty);
  });

  test('thinking bubble dot cycle', () {
    expect(thinkingDotCount(0.0), 0);
    expect(thinkingDotCount(0.25), 1);
    expect(thinkingDotCount(0.5), 2);
    expect(thinkingDotCount(0.75), 3);
    expect(thinkingDotCount(0.99), 3);
  });

  test('image-gen animation progress helpers', () {
    expect(simStep(0.0), greaterThan(0.0));
    expect(simStep(0.9), lessThan(0.92));
    expect(simStep(0.92), 0.92);
    expect(progressPercent(0.0), 0);
    expect(progressPercent(0.31), 31);
    expect(progressPercent(5.0), 99);
  });

  test('app starts in foreground (no stray notifications)', () {
    expect(AppState.isForeground, true);
  });

  test('code block theme + language helper', () {
    expect(codeLanguageFromClass('language-dart'), 'dart');
    expect(codeLanguageFromClass('language-js extra'), 'js');
    expect(codeLanguageFromClass(null), '');
    expect(codeLanguageFromClass(''), '');
    for (final k in ['root', 'keyword', 'string', 'comment', 'name', 'attr']) {
      expect(codeTheme.containsKey(k), true, reason: 'missing $k');
    }
    expect(codeTheme['root']!.backgroundColor, const Color(0xFF1E1E1E));
  });

  test('project round-trip', () {
    final p = Project(
      id: 'p1',
      name: 'Demo',
      artifacts: [
        ProjectArtifact(id: 'a1', kind: 'image', title: 'img', content: 'pic'),
      ],
    );
    final back = Project.fromMap(
      jsonDecode(jsonEncode(p.toMap())) as Map<String, dynamic>,
    );
    expect(back.name, 'Demo');
    expect(back.artifacts.length, 1);
  });

  test('voice strip', () {
    expect(VoiceService.stripForTest('**hi** `code` # h').contains('*'), false);
  });

  test('feature model registry covers all non-video features', () {
    // ignore: avoid_dynamic_calls
    final m = featureModels;
    for (final k in [
      'chat',
      'reasoning',
      'math',
      'coding',
      'explain',
      'writing',
      'summarize',
      'rewrite',
      'translation',
      'humor',
      'webSearch',
      'deepResearch',
      'news',
      'factCheck',
      'multiAgent',
      'imageGen',
      'imageEdit',
      'photoAnalysis',
      'diagram',
      'visualQA',
      'stt',
      'tts',
      'audioTranscription',
      'audioFile',
      'planner',
      'tools',
      'memory',
      'pdfFile',
      'docFile',
      'htmlFile',
      'jsFile',
      'cssFile',
      'zipFile',
      'pptFile',
      'excelFile',
      'imageFile',
      'contacts',
      'projects',
    ]) {
      expect(m.containsKey(k), true, reason: 'missing model for $k');
      expect(m[k]!.isNotEmpty, true);
    }
    expect(m.containsKey('textToVideo'), false);
  });

  test('tool router parses TOOL lines', () {
    final calls = ToolRouterService.parseCalls(
      'Thinking…\nTOOL: web_search {"query":"flutter"}\nTOOL: remember {"fact":"likes tea"}',
    );
    expect(calls.length, 2);
    expect(calls.first.name, 'web_search');
  });

  test('file intake chunks + csv preview', () {
    final chunks = FileIntakeService.chunk('a\n' * 4000);
    expect(chunks.isNotEmpty, true);
    final prev = FileIntakeService.csvPreview('a,b\n1,2\n3,4');
    expect(prev.contains('2 rows') || prev.contains('rows'), true);
  });

  test('reminder parses when', () {
    expect(ReminderService.parseWhen('in 10m drink water') != null, true);
    expect(ReminderService.parseWhen('at 23:59 test') != null, true);
  });

  test('export import round-trip', () {
    final json = ExportService.exportJson([
      {
        'title': 't',
        'personaId': 'study',
        'messages': [
          {'role': 'user', 'content': 'hi'},
        ],
      },
    ]);
    final back = ExportService.parseImport(json);
    expect(back.length, 1);
    expect(back.first['title'], 't');
  });

  test('no hardcoded API keys and Render backend models configured', () {
    expect(nvidiaApiKey, isEmpty);
    expect(groqApiKey, isEmpty);
    expect(mistralApiKey, isEmpty);
    expect(geminiApiKey, isEmpty);
    expect(tavilyApiKey, isEmpty);
    expect(
      nvidiaBackendBaseUrl,
      'https://nvidia-backend-gsgj.onrender.com',
    );
    expect(backendChatModels, [
      'poolside/laguna-xs-2.1',
      'thinkingmachines/inkling-2-small',
      'nvidia/nemotron-3-ultra-550b-a55b',
      'minimaxai/minimax-m3.1-flash',
      'stepfun-ai/step-5-preview',
    ]);
    expect(imageUnderstandingModels, [
      'thinkingmachines/inkling-2-small',
      'minimaxai/minimax-m3.1-flash',
      'stepfun-ai/step-5-preview',
    ]);
    expect(
      NvidiaService.resolveEndpointForModel('poolside/laguna-xs-2.1'),
      'https://nvidia-backend-gsgj.onrender.com/v1/chat/laguna-xs-2.1',
    );
    expect(
      NvidiaService.resolveEndpointForModel('stepfun-ai/step-5-preview'),
      'https://nvidia-backend-gsgj.onrender.com/v1/chat/step-5-preview',
    );
  });

  test('backend connection diagnostic reports 401 and 200 clearly', () async {
    final svc401 = NvidiaService(
      client: MockClient((req) async {
        if (req.method == 'GET') return http.Response('{"status":"ok"}', 200);
        return http.Response('{"error":{"message":"invalid gateway API key"}}', 401);
      }),
    );
    final res401 = await svc401.testConnection(testKey: '');
    expect(res401.ok, false);
    expect(res401.statusCode, 401);
    expect(res401.summary, contains('Gateway API key'));

    final svc200 = NvidiaService(
      client: MockClient((req) async {
        if (req.method == 'GET') return http.Response('{"status":"ok"}', 200);
        expect(req.headers['Authorization'], 'Bearer my_gw_key');
        expect(req.headers['x-api-key'], 'my_gw_key');
        return http.Response('{"choices":[{"message":{"content":"OK"}}]}', 200);
      }),
    );
    final res200 = await svc200.testConnection(testKey: 'my_gw_key');
    expect(res200.ok, true);
    expect(res200.statusCode, 200);

    expect(
      NvidiaService.normalizeGatewayKey('  "Bearer my_gw_key"  '),
      'my_gw_key',
    );
    expect(NvidiaService.normalizeGatewayKey("bearer 'abc_123'"), 'abc_123');
    expect(NvidiaService.normalizeGatewayKey('Bearer abc_123'), 'abc_123');
  });

  test('image understanding redirects only image turn then restores model', () async {
    expect(
      NvidiaService.resolveModelForRequest(
        selectedModel: 'poolside/laguna-xs-2.1',
        hasImage: true,
      ),
      'thinkingmachines/inkling-2-small',
    );
    expect(
      NvidiaService.resolveModelForRequest(
        selectedModel: 'nvidia/nemotron-3-ultra-550b-a55b',
        hasImage: true,
      ),
      'thinkingmachines/inkling-2-small',
    );
    expect(
      NvidiaService.resolveModelForRequest(
        selectedModel: 'minimaxai/minimax-m3.1-flash',
        hasImage: true,
      ),
      'minimaxai/minimax-m3.1-flash',
    );
    expect(
      NvidiaService.resolveModelForRequest(
        selectedModel: 'stepfun-ai/step-5-preview',
        hasImage: true,
      ),
      'stepfun-ai/step-5-preview',
    );

    final calls = <(String url, String model, String? auth)>[];
    final svc = NvidiaService(
      client: MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        calls.add((
          req.url.toString(),
          body['model'].toString(),
          req.headers['Authorization'],
        ));
        return http.Response(
          '{"choices":[{"message":{"content":"ok"}}]}',
          200,
        );
      }),
    );

    // Turn 1: text chat on poolside/laguna-xs-2.1
    await svc.complete(
      messages: svc.buildMessages(
        personaId: 'study',
        history: [],
        userText: 'hello',
      ),
      modelOverride: 'poolside/laguna-xs-2.1',
    );

    // Turn 2: image message requested on poolside/laguna-xs-2.1 -> redirects to inkling-2-small
    await svc.complete(
      messages: svc.buildVisionMessages(
        personaId: 'study',
        history: [],
        userText: 'what is in this photo?',
        imageDataUrl: 'data:image/png;base64,AA==',
      ),
      modelOverride: 'poolside/laguna-xs-2.1',
    );

    // Turn 3: next text message continues on poolside/laguna-xs-2.1
    await svc.complete(
      messages: svc.buildMessages(
        personaId: 'study',
        history: [],
        userText: 'continue chat',
      ),
      modelOverride: 'poolside/laguna-xs-2.1',
    );

    expect(calls.length, 3);
    expect(calls[0].$1, 'https://nvidia-backend-gsgj.onrender.com/v1/chat/laguna-xs-2.1');
    expect(calls[0].$2, 'poolside/laguna-xs-2.1');
    expect(calls[0].$3, null);

    expect(calls[1].$1, 'https://nvidia-backend-gsgj.onrender.com/v1/chat/inkling-2-small');
    expect(calls[1].$2, 'thinkingmachines/inkling-2-small');

    expect(calls[2].$1, 'https://nvidia-backend-gsgj.onrender.com/v1/chat/laguna-xs-2.1');
    expect(calls[2].$2, 'poolside/laguna-xs-2.1');
  });

  test('image understanding falls back from inkling-2-small to minimax-m3.1-flash', () async {
    final modelsTried = <String>[];
    final svc = NvidiaService(
      client: MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final m = body['model'].toString();
        modelsTried.add(m);
        if (m == 'thinkingmachines/inkling-2-small') {
          return http.Response('{"error":"busy"}', 503);
        }
        return http.Response(
          '{"choices":[{"message":{"content":"saw a cat"}}]}',
          200,
        );
      }),
    );

    final reply = await svc.complete(
      messages: svc.buildVisionMessages(
        personaId: 'study',
        history: [],
        userText: 'describe image',
        imageDataUrl: 'data:image/png;base64,AA==',
      ),
      modelOverride: 'nvidia/nemotron-3-ultra-550b-a55b',
    );

    expect(reply, 'saw a cat');
    expect(modelsTried, [
      'thinkingmachines/inkling-2-small',
      'minimaxai/minimax-m3.1-flash',
    ]);
  });

  test('backend AI completion routes to Render endpoint', () async {
    const gatewayKey = String.fromEnvironment('GATEWAY_API_KEY');
    final svc = gatewayKey.isNotEmpty
        ? NvidiaService(gatewayApiKey: gatewayKey)
        : NvidiaService(
            client: MockClient((req) async {
              expect(
                req.url.toString(),
                startsWith('https://nvidia-backend-gsgj.onrender.com/'),
              );
              return http.Response(
                '{"choices":[{"message":{"content":"AI Online"}}]}',
                200,
              );
            }),
          );
    final reply = await svc.complete(
      messages: [
        {'role': 'user', 'content': 'Say "AI Online" in 2 words'},
      ],
      maxTokens: 15,
    );
    expect(reply.isNotEmpty, true);
  });

  test('pollinations URL builder and dimension parser', () {
    expect(PollinationsService.parseDimensions('1280x720'), (1280, 720));
    expect(PollinationsService.parseDimensions('invalid'), (1024, 1024));
    expect(PollinationsService.parseDimensions('100x5000'), (256, 2048));

    final pubUrl = PollinationsService.buildImageUrl(
      prompt: 'cyberpunk cat',
      width: 1280,
      height: 720,
      model: 'flux',
      seed: 42,
      enhance: true,
      negativePrompt: 'blurry',
    );
    expect(pubUrl.startsWith('https://image.pollinations.ai/prompt/'), true);
    expect(pubUrl.contains('width=1280'), true);
    expect(pubUrl.contains('height=720'), true);
    expect(pubUrl.contains('model=flux'), true);
    expect(pubUrl.contains('seed=42'), true);
    expect(pubUrl.contains('enhance=true'), true);
    expect(pubUrl.contains('negative=blurry'), true);

    final gwUrl = PollinationsService.buildImageUrl(
      prompt: 'cyberpunk cat',
      seed: 7,
      useGateway: true,
    );
    expect(gwUrl.startsWith('https://gen.pollinations.ai/image/'), true);
  });

  test('pollinations generation, error handling, and gateway fallback', () async {
    final okSvc = PollinationsService(
      client: MockClient((req) async {
        return http.Response.bytes(
          [0xFF, 0xD8, 0xFF, 0xE0],
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      }),
    );
    final res = await okSvc.generateImage(
      prompt: 'red sports car',
      model: 'sana',
      size: '1280x720',
      seed: 123,
    );
    expect(res.url.contains('image.pollinations.ai/prompt/'), true);
    expect(res.model, 'sana');
    expect(res.width, 1280);
    expect(res.height, 720);
    expect(res.seed, 123);

    // Gateway 401 automatically falls back to free public endpoint.
    final fallbackSvc = PollinationsService(
      client: MockClient((req) async {
        if (req.url.host == 'gen.pollinations.ai') {
          expect(req.headers['Authorization'], 'Bearer test_key');
          return http.Response('{"error":"unauthorized"}', 401);
        }
        return http.Response.bytes(
          [0xFF, 0xD8, 0xFF, 0xE0],
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      }),
    );
    final fbRes = await fallbackSvc.generateImage(
      prompt: 'mountain lake',
      apiKey: 'test_key',
      seed: 99,
    );
    expect(fbRes.url.contains('image.pollinations.ai/prompt/'), true);

    // Non-image content-type or 500 throws PollinationsException.
    final errSvc = PollinationsService(
      client: MockClient((_) async => http.Response('error', 500)),
    );
    expect(
      () => errSvc.generateImage(prompt: 'sunset'),
      throwsA(isA<PollinationsException>()),
    );

    // Parses JSON error messages (e.g. 402 rate limit).
    final limitSvc = PollinationsService(
      client: MockClient(
        (_) async => http.Response(
          '{"status":402,"error":{"code":"FREE_LIMIT","message":"Free limit reached: wait 30s"}}',
          402,
        ),
      ),
    );
    expect(
      () => limitSvc.generateImage(prompt: 'sunset'),
      throwsA(
        isA<PollinationsException>().having(
          (e) => e.message,
          'message',
          contains('Free limit reached: wait 30s'),
        ),
      ),
    );

    // Transient 503 retries once and succeeds.
    var calls = 0;
    final retrySvc = PollinationsService(
      client: MockClient((_) async {
        calls++;
        if (calls == 1) return http.Response('busy', 503);
        return http.Response.bytes(
          [0xFF, 0xD8, 0xFF, 0xE0],
          200,
          headers: {'content-type': 'image/jpeg'},
        );
      }),
    );
    final retryRes = await retrySvc.generateImage(prompt: 'forest', seed: 5);
    expect(calls, 2);
    expect(retryRes.seed, 5);
  });

  test('live Image generation creates valid image URL', () async {
    final svc = NvidiaService();
    final url = await svc.generateImage(prompt: 'blue cute robot icon');
    expect(url.startsWith('https://'), true);
    expect(url.contains('pollinations.ai') || url.contains('http'), true);
  });

  test('FileIntakeService extracts compressed docx, pptx, and xlsx XML', () async {
    final tmp = Directory.systemTemp.createTempSync('mybot_intake_test_');
    try {
      Future<String> writeZip(String name, Map<String, String> entries) async {
        final arch = Archive();
        for (final e in entries.entries) {
          final bytes = utf8.encode(e.value);
          arch.addFile(ArchiveFile(e.key, bytes.length, bytes));
        }
        final zipped = ZipEncoder().encode(arch);
        final f = File('${tmp.path}/$name');
        await f.writeAsBytes(zipped);
        return FileIntakeService.readAsText(f);
      }

      final docText = await writeZip('sample.docx', {
        'word/document.xml':
            '<w:document><w:body><w:p><w:r><w:t>Hello WordDoc</w:t></w:r></w:p></w:body></w:document>',
      });
      expect(docText, contains('Hello WordDoc'));

      final pptText = await writeZip('deck.pptx', {
        'ppt/slides/slide1.xml':
            '<p:sld><p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>Slide One Title</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld></p:sld>',
      });
      expect(pptText, contains('Slide One Title'));

      final xlsxText = await writeZip('sheet.xlsx', {
        'xl/sharedStrings.xml':
            '<sst><si><t>RevenueQ1</t></si><si><t>Profit42</t></si></sst>',
      });
      expect(xlsxText, contains('RevenueQ1'));
      expect(xlsxText, contains('Profit42'));
    } finally {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    }
  });

  test('DeepResearchService.multiAgent preserves sources and fails if all sub-agents fail', () async {
    final search = WebSearchService(
      primary: TavilyProvider(
        apiKey: 'test',
        client: MockClient(
          (_) async => http.Response(
            '{"results":[{"title":"Example Paper","url":"https://example.org/paper","content":"Evidence snippet"}]}',
            200,
          ),
        ),
      ),
    );

    final okDr = DeepResearchService(
      ai: NvidiaService(
        client: MockClient(
          (_) async => http.Response(
            '{"choices":[{"message":{"content":"Synthesized point"}}]}',
            200,
          ),
        ),
      ),
      search: search,
    );
    final okRes = await okDr.multiAgent('quantum computing');
    expect(okRes.answer, 'Synthesized point');
    expect(okRes.sources.length, 1);
    expect(okRes.sources.first.url, 'https://example.org/paper');

    final failDr = DeepResearchService(
      ai: NvidiaService(
        client: MockClient((_) async => http.Response('{"error":"down"}', 503)),
      ),
      search: search,
    );
    expect(
      () => failDr.multiAgent('quantum computing'),
      throwsA(isA<NvidiaException>()),
    );
  });

  test('ImageEditService.editResult returns image result and ToolRouter forwards modelOverride', () async {
    final editSvc = ImageEditService(
      client: MockClient((_) async => http.Response.bytes(
            [0xFF, 0xD8, 0xFF, 0xE0],
            200,
            headers: {'content-type': 'image/jpeg'},
          )),
    );
    final edited = await editSvc.editResult(
      instruction: 'golden hour lighting',
      baseDescription: 'city skyline',
      kind: 'bg',
    );
    expect(edited.url.contains('pollinations.ai'), true);
    expect(edited.model, pollinationsDefaultModel);
    expect(edited.url, contains('golden'));

    final models = <String>[];
    final router = ToolRouterService(
      ai: NvidiaService(
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          models.add(body['model'].toString());
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '1. Step A\n2. Step B'},
                },
              ],
            }),
            200,
          );
        }),
      ),
    );
    await router.route('check weather', modelOverride: 'stepfun-ai/step-5-preview');
    await router.plan('deploy app', modelOverride: 'stepfun-ai/step-5-preview');
    expect(models, ['stepfun-ai/step-5-preview', 'stepfun-ai/step-5-preview']);
  });
}
