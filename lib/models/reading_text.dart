/// A passage the learner reads and taps words in.
class ReadingText {
  const ReadingText({
    this.id,
    required this.title,
    required this.body,
    this.level = '',
    this.source = importedSource,
    this.createdAt,
  });

  static const bundledSource = 'bundled';
  static const importedSource = 'import';

  final int? id;
  final String title;
  final String body;
  final String level;
  final String source;
  final DateTime? createdAt;

  bool get isBundled => source == bundledSource;

  /// Paragraphs are separated by blank lines.
  List<String> get paragraphs => body
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'body': body,
    'level': level,
    'source': source,
    'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
  };

  factory ReadingText.fromMap(Map<String, Object?> map) => ReadingText(
    id: map['id'] as int?,
    title: map['title'] as String,
    body: map['body'] as String,
    level: (map['level'] as String?) ?? '',
    source: (map['source'] as String?) ?? importedSource,
    createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
  );
}
