class ProjectArtifact {
  final String id;
  final String
  kind; // image | file | code | text | pdf | audio | archive | link
  final String title;
  final String content;
  final String? url;
  final String? filePath;
  final DateTime createdAt;

  ProjectArtifact({
    required this.id,
    required this.kind,
    required this.title,
    required this.content,
    this.url,
    this.filePath,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'id': id,
    'kind': kind,
    'title': title,
    'content': content,
    'url': url,
    'filePath': filePath,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ProjectArtifact.fromMap(Map m) => ProjectArtifact(
    id: (m['id'] ?? '').toString(),
    kind: (m['kind'] ?? 'text').toString(),
    title: (m['title'] ?? 'Artifact').toString(),
    content: (m['content'] ?? '').toString(),
    url: m['url']?.toString(),
    filePath: m['filePath']?.toString(),
    createdAt:
        DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? DateTime.now(),
  );
}

class Project {
  final String id;
  String name;
  String description;
  final DateTime createdAt;
  DateTime updatedAt;
  List<ProjectArtifact> artifacts;

  Project({
    required this.id,
    required this.name,
    this.description = '',
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ProjectArtifact>? artifacts,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       artifacts = artifacts ?? [];

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'artifacts': artifacts.map((a) => a.toMap()).toList(),
  };

  factory Project.fromMap(Map m) => Project(
    id: (m['id'] ?? '').toString(),
    name: (m['name'] ?? 'Untitled project').toString(),
    description: (m['description'] ?? '').toString(),
    createdAt:
        DateTime.tryParse(m['createdAt']?.toString() ?? '') ?? DateTime.now(),
    updatedAt:
        DateTime.tryParse(m['updatedAt']?.toString() ?? '') ?? DateTime.now(),
    artifacts: ((m['artifacts'] as List?) ?? [])
        .whereType<Map>()
        .map(ProjectArtifact.fromMap)
        .toList(),
  );
}
