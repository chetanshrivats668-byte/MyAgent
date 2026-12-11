import 'chat_message.dart';

class Conversation {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;
  String personaId;
  bool pinned;
  List<ChatMessage> messages;

  Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.personaId,
    this.pinned = false,
    List<ChatMessage>? messages,
  }) : messages = messages ?? [];

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'personaId': personaId,
    'pinned': pinned,
    'messages': messages.map((m) => m.toMap()).toList(),
  };

  factory Conversation.fromMap(Map m) => Conversation(
    id: (m['id'] ?? '').toString(),
    title: (m['title'] ?? 'New chat').toString(),
    createdAt:
        DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? DateTime.now(),
    updatedAt:
        DateTime.tryParse(m['updatedAt']?.toString() ?? '') ?? DateTime.now(),
    personaId: (m['personaId'] ?? 'study').toString(),
    pinned: m['pinned'] == true,
    messages: ((m['messages'] as List?) ?? [])
        .whereType<Map>()
        .map(ChatMessage.fromMap)
        .toList(),
  );
}
