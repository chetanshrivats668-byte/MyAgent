import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:mybot/config/app_config.dart';
import 'package:mybot/config/app_theme.dart';
import 'package:mybot/models/chat_message.dart';
import 'package:mybot/models/conversation.dart';
import 'package:mybot/screens/jobs_screen.dart';
import 'package:mybot/screens/reminders_screen.dart';
import 'package:mybot/screens/settings_screen.dart';
import 'package:mybot/services/storage_service.dart';
import 'package:mybot/widgets/app_drawer.dart';
import 'package:mybot/widgets/message_bubble.dart';
import 'package:mybot/widgets/message_composer.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('mybot_widget_test_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConfig.authBox);
    await Hive.openBox(AppConfig.chatBox);
    await Hive.openBox(AppConfig.settingsBox);
  });

  tearDownAll(() async {
    try {
      await Hive.close().timeout(const Duration(seconds: 2));
    } catch (_) {}
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  testWidgets('detailed left drawer renders agents, chats, and workspace tools', (
    tester,
  ) async {
    final conv = Conversation(
      id: 'c1',
      title: 'Quantum Notes',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      personaId: 'study',
      pinned: true,
      messages: [
        ChatMessage(
          id: 'm1',
          conversationId: 'c1',
          role: 'user',
          content: 'Explain superposition',
          timestamp: DateTime(2026, 1, 1),
          personaId: 'study',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          drawer: MybotDrawer(
            conversations: [conv],
            currentConversationId: 'c1',
            activePersonaId: 'study',
            onNewChat: () {},
            onSelectPersona: (_) {},
            onSelectConversation: (_) {},
            onGenerateImage: () {},
            onThemeToggle: () {},
            onSignOut: () {},
          ),
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('New Chat'), findsOneWidget);
    expect(find.text('Image'), findsOneWidget);
    expect(find.text('SPECIALIST AGENTS'), findsOneWidget);
    expect(find.text('PINNED CHATS'), findsOneWidget);
    expect(find.text('Quantum Notes'), findsOneWidget);

    final listScrollable = find
        .descendant(
          of: find.byKey(const ValueKey('mybot_drawer_scroll')),
          matching: find.byType(Scrollable),
        )
        .first;

    await tester.scrollUntilVisible(
      find.text('WORKSPACE & TOOLS'),
      200,
      scrollable: listScrollable,
    );
    expect(find.text('WORKSPACE & TOOLS'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Projects'),
      200,
      scrollable: listScrollable,
    );
    expect(find.text('Projects'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Automations & Plugins'),
      200,
      scrollable: listScrollable,
    );
    expect(find.text('Automations & Plugins'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Skills & Workflows'),
      200,
      scrollable: listScrollable,
    );
    expect(find.text('Skills & Workflows'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Terminal'),
      200,
      scrollable: listScrollable,
    );
    expect(find.text('Terminal'), findsOneWidget);
  });

  testWidgets('message composer triggers image studio and send', (
    tester,
  ) async {
    var sent = false;
    var imgTapped = false;
    final ctrl = TextEditingController(text: 'Hello');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: MessageComposer(
            controller: ctrl,
            loading: false,
            listening: false,
            personaName: 'Study',
            onSend: () => sent = true,
            onMic: () {},
            onAttach: () {},
            onImageGen: () => imgTapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Generate image (Pollinations AI)'));
    await tester.tap(find.byTooltip('Send'));
    expect(imgTapped, true);
    expect(sent, true);
    ctrl.dispose();
  });

  testWidgets('message bubble displays persona badge and timestamp', (
    tester,
  ) async {
    final msg = ChatMessage(
      id: 'm2',
      conversationId: 'c1',
      role: 'assistant',
      content: 'Here is a clean answer.',
      timestamp: DateTime(2026, 1, 1, 9, 5),
      personaId: 'coder',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: MessageBubble(message: msg)),
      ),
    );

    expect(find.text('Coder'), findsOneWidget);
    expect(find.text('09:05'), findsOneWidget);
    expect(find.text('Here is a clean answer.'), findsOneWidget);
  });

  testWidgets('drawer chat menu deletes conversation after confirmation', (
    tester,
  ) async {
    final conv = Conversation(
      id: 'del_c1',
      title: 'Old Brainstorm',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      personaId: 'study',
    );
    await tester.runAsync(() => StorageService.saveConversation(conv));
    expect(StorageService.loadConversations().any((c) => c.id == 'del_c1'), true);

    Conversation? deleted;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          drawer: MybotDrawer(
            conversations: [conv],
            currentConversationId: 'del_c1',
            activePersonaId: 'study',
            onNewChat: () {},
            onSelectPersona: (_) {},
            onSelectConversation: (_) {},
            onDeleteConversation: (c) => deleted = c,
            onThemeToggle: () {},
            onSignOut: () {},
          ),
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Chat options'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete chat'));
    await tester.pumpAndSettle();

    expect(find.text('Delete chat?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(deleted?.id, 'del_c1');
    expect(
      StorageService.loadConversations().any((c) => c.id == 'del_c1'),
      false,
    );
  });

  testWidgets('message bubble triggers delete message callback', (
    tester,
  ) async {
    var deleted = false;
    final msg = ChatMessage(
      id: 'm_del',
      conversationId: 'c1',
      role: 'user',
      content: 'Remove me',
      timestamp: DateTime(2026, 1, 1),
      personaId: 'study',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MessageBubble(message: msg, onDelete: () => deleted = true),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Delete message'));
    expect(deleted, true);
  });

  testWidgets('settings, automations, and reminders screens render cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Render AI Gateway'), findsOneWidget);
    expect(find.text('Test Backend'), findsOneWidget);
    expect(find.text('Save All Settings'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const JobsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Automations'), findsOneWidget);
    expect(find.text('New Job'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const RemindersScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Schedule Reminder'), findsWidgets);
  });
}
