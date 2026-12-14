import 'package:flutter/foundation.dart';

import '../models/reading_text.dart';
import '../models/vocabulary.dart';
import '../models/word_progress.dart';
import '../services/database_helper.dart';
import '../services/progress_repository.dart';
import '../services/reading_tokenizer.dart';

/// What happened in one reading session, shown when the learner finishes.
class ReadingSummary {
  const ReadingSummary({required this.marked, required this.reviewed});

  /// Words tapped as weak.
  final int marked;

  /// Weak or learning words that were read without a tap.
  final int reviewed;
}

/// Reading list plus the state of the passage being read: which words were
/// tapped (and so became weak) and what each word's progress is.
class ReadingProvider extends ChangeNotifier {
  ReadingProvider({DatabaseHelper? database, ProgressRepository? progress})
    : _db = database ?? DatabaseHelper.instance,
      _progress = progress ?? ProgressRepository.instance;

  final DatabaseHelper _db;
  final ProgressRepository _progress;

  List<ReadingText> _texts = [];
  List<ReadingText> get texts => _texts;
  bool _loading = false;
  bool get isLoading => _loading;

  List<Vocabulary>? _vocabularies;

  ReadingText? _current;
  ReadingText? get current => _current;
  List<List<ReadingToken>> _paragraphs = [];
  List<List<ReadingToken>> get paragraphs => _paragraphs;

  final Map<String, WordProgress> _progressByUid = {};
  final Set<String> _marked = {};
  final Map<String, String> _senseChoice = {};
  bool _finished = false;
  int _reviewed = 0;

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
    _progressByUid.clear();
    _finished = false;
    _reviewed = 0;
    _current = text;
    _paragraphs = [for (final p in text.paragraphs) tokenizer.tokenize(p)];
    final uids = <String>{
      for (final paragraph in _paragraphs)
        for (final token in paragraph)
          for (final sense in token.senses)
            if (sense.uid != null) sense.uid!,
    };
    _progressByUid.addAll(await _progress.progressForUids(uids));
    notifyListeners();
  }

  /// The sense of [token] the learner is working with: the one they chose,
  /// otherwise the first (library word, then lowest TOCFL band).
  Vocabulary selectedSense(ReadingToken token) {
    final chosen = _senseChoice[token.text];
    if (chosen != null) {
      for (final sense in token.senses) {
        if (sense.uid == chosen) return sense;
      }
    }
    return token.senses.first;
  }

  /// Tapped as weak in this session.
  bool isMarked(ReadingToken token) {
    if (!token.isWord) return false;
    final uid = selectedSense(token).uid;
    return uid != null && _marked.contains(uid);
  }

  /// Tapped now, or already weak from earlier sessions.
  bool isWeak(ReadingToken token) {
    if (!token.isWord) return false;
    if (isMarked(token)) return true;
    final uid = selectedSense(token).uid;
    return uid != null && _progressByUid[uid]?.state == WordState.weak;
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
    if (previous.uid == sense.uid) return;
    final wasMarked = isMarked(token);
    await _unmark(previous);
    if (sense.uid != null) _senseChoice[token.text] = sense.uid!;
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
    final uid = sense.uid;
    if (uid == null || !_marked.add(uid)) return;
    final progress = await _progress.record(
      uid,
      ReviewResult.fail,
      source: ProgressRepository.sourceReading,
      textId: _current?.id,
    );
    if (progress != null) _progressByUid[uid] = progress;
    notifyListeners();
  }

  Future<void> _unmark(Vocabulary sense) async {
    final uid = sense.uid;
    if (uid == null || !_marked.remove(uid)) return;
    await _progress.undoLastFail(uid, textId: _current?.id);
    final restored = await _progress.progressForUids([uid]);
    final progress = restored[uid];
    if (progress == null) {
      _progressByUid.remove(uid);
    } else {
      _progressByUid[uid] = progress;
    }
    notifyListeners();
  }

  /// Ends the session. Words that already have progress and were read
  /// without a tap count as half a pass each. Safe to call twice.
  Future<ReadingSummary> finish() async {
    if (!_finished) {
      _finished = true;
      final seen = <String>{};
      for (final paragraph in _paragraphs) {
        for (final token in paragraph) {
          if (!token.isWord) continue;
          final uid = selectedSense(token).uid;
          if (uid == null || !seen.add(uid)) continue;
          if (_marked.contains(uid) || !_progressByUid.containsKey(uid)) {
            continue;
          }
          final progress = await _progress.record(
            uid,
            ReviewResult.softPass,
            source: ProgressRepository.sourceReading,
            textId: _current?.id,
          );
          if (progress != null) {
            _progressByUid[uid] = progress;
            _reviewed++;
          }
        }
      }
      notifyListeners();
    }
    return ReadingSummary(marked: _marked.length, reviewed: _reviewed);
  }
}
