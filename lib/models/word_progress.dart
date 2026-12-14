/// Where a word stands in the learner's memory.
enum WordState { weak, learning, strong }

/// Outcome of one attempt at a word.
enum ReviewResult {
  /// Forgotten or looked up while reading, or answered wrongly.
  fail,

  /// Answered correctly.
  pass,

  /// Read past without looking it up. Counts as half a [pass].
  softPass,
}

/// Spaced-repetition state of one word, keyed by `Vocabulary.uid`.
class WordProgress {
  const WordProgress({
    required this.uid,
    required this.dueAt,
    this.box = 0,
    this.failCount = 0,
    this.passCount = 0,
    this.streak = 0,
    this.lapses = 0,
    this.softCount = 0,
    this.lastResultAt,
    this.weakSince,
    this.isLeech = false,
  });

  final String uid;

  /// Leitner box, 0 (just failed) to 6 (longest interval).
  final int box;
  final int failCount;
  final int passCount;

  /// Passes in a row since the last fail.
  final int streak;

  /// Fails since the word last became strong. Enough of them make a leech.
  final int lapses;

  /// Half-passes collected towards the next full pass.
  final int softCount;
  final DateTime dueAt;
  final DateTime? lastResultAt;
  final DateTime? weakSince;
  final bool isLeech;

  WordState get state => box <= 1
      ? WordState.weak
      : box >= 5
      ? WordState.strong
      : WordState.learning;

  WordProgress copyWith({
    int? box,
    int? failCount,
    int? passCount,
    int? streak,
    int? lapses,
    int? softCount,
    DateTime? dueAt,
    DateTime? lastResultAt,
    DateTime? weakSince,
    bool clearWeakSince = false,
    bool? isLeech,
  }) => WordProgress(
    uid: uid,
    box: box ?? this.box,
    failCount: failCount ?? this.failCount,
    passCount: passCount ?? this.passCount,
    streak: streak ?? this.streak,
    lapses: lapses ?? this.lapses,
    softCount: softCount ?? this.softCount,
    dueAt: dueAt ?? this.dueAt,
    lastResultAt: lastResultAt ?? this.lastResultAt,
    weakSince: clearWeakSince ? null : (weakSince ?? this.weakSince),
    isLeech: isLeech ?? this.isLeech,
  );

  Map<String, Object?> toMap() => {
    'uid': uid,
    'box': box,
    'fail_count': failCount,
    'pass_count': passCount,
    'streak': streak,
    'lapses': lapses,
    'soft_count': softCount,
    'due_at': dueAt.toIso8601String(),
    'last_result_at': lastResultAt?.toIso8601String(),
    'weak_since': weakSince?.toIso8601String(),
    'is_leech': isLeech ? 1 : 0,
  };

  factory WordProgress.fromMap(Map<String, Object?> map) => WordProgress(
    uid: map['uid'] as String,
    box: (map['box'] as int?) ?? 0,
    failCount: (map['fail_count'] as int?) ?? 0,
    passCount: (map['pass_count'] as int?) ?? 0,
    streak: (map['streak'] as int?) ?? 0,
    lapses: (map['lapses'] as int?) ?? 0,
    softCount: (map['soft_count'] as int?) ?? 0,
    dueAt: DateTime.parse(map['due_at'] as String),
    lastResultAt: _date(map['last_result_at']),
    weakSince: _date(map['weak_since']),
    isLeech: ((map['is_leech'] as int?) ?? 0) == 1,
  );

  static DateTime? _date(Object? value) {
    final text = value as String?;
    return text == null || text.isEmpty ? null : DateTime.parse(text);
  }
}

/// Counts shown on the dashboard.
class ProgressSummary {
  const ProgressSummary({
    this.weak = 0,
    this.due = 0,
    this.learning = 0,
    this.strong = 0,
    this.leeches = 0,
  });

  const ProgressSummary.empty() : this();

  final int weak;

  /// Learning or strong words whose review date has come.
  final int due;
  final int learning;
  final int strong;
  final int leeches;

  int get tracked => weak + learning + strong;
}
