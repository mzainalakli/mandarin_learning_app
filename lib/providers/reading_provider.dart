import 'package:flutter/foundation.dart';

import '../models/reading_text.dart';
import '../models/vocabulary.dart';
import '../services/database_helper.dart';
import '../services/reading_tokenizer.dart';

/// What happened in one reading session, shown when the learner finishes.
class ReadingSummary {
  const ReadingSummary({required this.marked, required this.reviewed});

  /// Words tapped as weak.
  final int marked;

  /// Different words in the passage that were not tapped.
  final int reviewed;
}

/// Reading list plus the state of the passage being read: which words were
/// tapped (and so became weak) and what each word's progress is.
class ReadingProvider extends ChangeNotifier {
  ReadingProvider({DatabaseHelper? database})
    : _db = database ?? DatabaseHelper.instance;

  final DatabaseHelper _db;

  List<ReadingText> _texts = [];
  List<ReadingText> get texts => _texts;
  bool _loading = false;
  bool get isLoading => _loading;

  List<Vocabulary>? _vocabularies;

  ReadingText? _current;
  ReadingText? get current => _current;
  List<List<ReadingToken>> _paragraphs = [];
  List<List<ReadingToken>> get paragraphs => _paragraphs;

  /// Words that are already weak from earlier sessions (by vocab id).
  Set<int> _weakIds = {};
  final Map<int, ReadingMark> _marked = {};
  final Map<String, int> _senseChoice = {};

  Future<void> loadTexts() async {
    _loading = true;
    notifyListeners();
    try {
      await _db.ensureBundledReadings();
      _texts = await _db.getReadingTexts();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> importText({required String title, required String body}) async {
    await _db.insertReadingText(
      ReadingText(title: title.trim(), body: body.trim()),
    );
    _texts = await _db.getReadingTexts();
    notifyListeners();
  }

  /// Saves a new title and body for a text the learner added.
  Future<void> updateText(
    int id, {
    required String title,
    required String body,
  }) async {
    await _db.updateReadingText(id, title: title.trim(), body: body.trim());
    _texts = await _db.getReadingTexts();
    notifyListeners();
  }

  Future<void> deleteText(int id) async {
    await _db.deleteReadingText(id);
    _texts = await _db.getReadingTexts();
    notifyListeners();
  }

  /// Opens [text] for reading and forgets the previous session.
  Future<void> open(ReadingText text) async {
    _vocabularies ??= await _db.getAllVocabulariesUnpaged();
    final preferred = await _db.getAllLibraryVocabIds();
    final tokenizer = ReadingTokenizer(_vocabularies!, preferredIds: preferred);
    _marked.clear();
    _senseChoice.clear();
    _current = text;
    _paragraphs = [for (final p in text.paragraphs) tokenizer.tokenize(p)];
    final ids = <int>{
      for (final paragraph in _paragraphs)
        for (final token in paragraph)
          for (final sense in token.senses)
            if (sense.id != null) sense.id!,
    };
    _weakIds = (await _db.getWeakestIds(limit: 100000)).toSet().intersection(ids);
    notifyListeners();
  }

  /// The sense of [token] the learner is working with: the one they chose,
  /// otherwise the first (library word, then lowest TOCFL band).
  Vocabulary selectedSense(ReadingToken token) {
    final chosen = _senseChoice[token.text];
    if (chosen != null) {
      for (final sense in token.senses) {
        if (sense.id == chosen) return sense;
      }
    }
    return token.senses.first;
  }

  /// Tapped as weak in this session.
  bool isMarked(ReadingToken token) {
    if (!token.isWord) return false;
    final id = selectedSense(token).id;
    return id != null && _marked.containsKey(id);
  }

  /// Tapped now, or already weak from earlier sessions.
  bool isWeak(ReadingToken token) {
    if (!token.isWord) return false;
    if (isMarked(token)) return true;
    final id = selectedSense(token).id;
    return id != null && _weakIds.contains(id);
  }

  /// Marks the word as weak (once per session) and returns its sense.
  Future<Vocabulary> tap(ReadingToken token) async {
    final sense = selectedSense(token);
    await _mark(sense);
    return sense;
  }

  /// Switches [token] to another [sense] of the same spelling: the mark
  /// moves from the old sense to the new one.
  Future<void> chooseSense(ReadingToken token, Vocabulary sense) async {
    final previous = selectedSense(token);
    if (previous.id == sense.id) return;
    final wasMarked = isMarked(token);
    await _unmark(previous);
    if (sense.id != null) _senseChoice[token.text] = sense.id!;
    if (wasMarked) await _mark(sense);
    notifyListeners();
  }

  /// "I actually knew it" / "mark it after all".
  Future<void> toggleMark(ReadingToken token) async {
    final sense = selectedSense(token);
    if (isMarked(token)) {
      await _unmark(sense);
    } else {
      await _mark(sense);
    }
  }

  Future<void> _mark(Vocabulary sense) async {
    final id = sense.id;
    if (id == null || _marked.containsKey(id)) return;
    _marked[id] = await _db.recordReadingMiss(id);
    notifyListeners();
  }

  Future<void> _unmark(Vocabulary sense) async {
    final id = sense.id;
    final mark = id == null ? null : _marked.remove(id);
    if (id == null || mark == null) return;
    await _db.undoReadingMiss(id, mark);
    notifyListeners();
  }

  /// Summary of the session. Each tap is saved at once, so there is
  /// nothing left to write here.
  ReadingSummary finish() {
    final words = <int>{
      for (final paragraph in _paragraphs)
        for (final token in paragraph)
          if (token.isWord) ?selectedSense(token).id,
    };
    return ReadingSummary(
      marked: _marked.length,
      reviewed: words.length - _marked.length,
    );
  }
}
