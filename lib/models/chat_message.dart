class SourceCitation {
  final String title;
  final String url;
  final String domain;
  final String? publishedDate;

  const SourceCitation({
    required this.title,
    required this.url,
    required this.domain,
    this.publishedDate,
  });

  Map<String, dynamic> toMap() => {
    'title': title,
    'url': url,
    'domain': domain,
    'publishedDate': publishedDate,
  };

  factory SourceCitation.fromMap(Map m) => SourceCitation(
    title: (m['title'] ?? '').toString(),
    url: (m['url'] ?? '').toString(),
    domain: (m['domain'] ?? '').toString(),
    publishedDate: m['publishedDate']?.toString(),
  );
}

/// A generated file attached to a chat message.
class GeneratedFile {
  final String fileName;
  final String url; // remote URL or local path
  final String type; // image, audio, video, html, code, pdf, zip, other
  final int? sizeBytes;

  const GeneratedFile({
    required this.fileName,
    required this.url,
    required this.type,
    this.sizeBytes,
  });

  Map<String, dynamic> toMap() => {
    'fileName': fileName,
    'url': url,
    'type': type,
    'sizeBytes': sizeBytes,
  };

  factory GeneratedFile.fromMap(Map m) => GeneratedFile(
    fileName: (m['fileName'] ?? '').toString(),
    url: (m['url'] ?? '').toString(),
    type: (m['type'] ?? 'other').toString(),
    sizeBytes: m['sizeBytes'] as int?,
  );
}

class ChatMessage {
  final String id;
  final String conversationId;
  final String role; // user | assistant | system
  final String content;
  final DateTime timestamp;
  final String personaId;
  final List<SourceCitation> sources;
  final String? error;
  final String? localImagePath;
  final String? generatedImageUrl;

  /// Any AI-generated files (audio, video, html, zip, mp3, etc.)
  final List<GeneratedFile> generatedFiles;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.timestamp,
    required this.personaId,
    this.sources = const [],
    this.error,
    this.localImagePath,
    this.generatedImageUrl,
    this.generatedFiles = const [],
  });

  bool get isUser => role == 'user';
  bool get hasError => error != null && error!.isNotEmpty;

  /// True if this message has any downloadable/generated content.
  bool get hasDownloadableContent =>
      generatedImageUrl != null || generatedFiles.isNotEmpty;

  Map<String, dynamic> toMap() => {
    'id': id,
    'conversationId': conversationId,
    'role': role,
    'content': content,
    'timestamp': timestamp.toIso8601String(),
    'personaId': personaId,
    'sources': sources.map((s) => s.toMap()).toList(),
    'error': error,
    'localImagePath': localImagePath,
    'generatedImageUrl': generatedImageUrl,
    'generatedFiles': generatedFiles.map((f) => f.toMap()).toList(),
  };

  factory ChatMessage.fromMap(Map m) => ChatMessage(
    id: (m['id'] ?? '').toString(),
    conversationId: (m['conversationId'] ?? '').toString(),
    role: (m['role'] ?? 'user').toString(),
    content: (m['content'] ?? '').toString(),
    timestamp:
        DateTime.tryParse(m['timestamp']?.toString() ?? '') ?? DateTime.now(),
    personaId: (m['personaId'] ?? 'study').toString(),
    sources: ((m['sources'] as List?) ?? [])
        .whereType<Map>()
        .map(SourceCitation.fromMap)
        .toList(),
    error: m['error']?.toString(),
    localImagePath: m['localImagePath']?.toString(),
    generatedImageUrl: m['generatedImageUrl']?.toString(),
    generatedFiles: ((m['generatedFiles'] as List?) ?? [])
        .whereType<Map>()
        .map(GeneratedFile.fromMap)
        .toList(),
  );
}
