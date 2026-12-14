import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../models/vocabulary.dart';
import '../models/word_progress.dart';
import 'database_helper.dart';
import 'progress_scheduler.dart';
import 'weak_session_planner.dart';

/// Reads and writes per-word progress and the review history.
class ProgressRepository {
  ProgressRepository._();
  static final ProgressRepository instance = ProgressRepository._();

  /// Where a result came from; stored in `review_events.source`.
  static const sourceReading = 'reading';
  static const sourceQuiz = 'quiz';

  Future<Database> get _db => DatabaseHelper.instance.database;

  Future<WordProgress?> getProgress(String uid) async {
    final rows = await (await _db).query(
      'word_progress',
      where: 'uid = ?',
      whereArgs: [uid],
      limit: 1,
    );
    return rows.isEmpty ? null : WordProgress.fromMap(rows.first);
  }

  /// Progress for the words in [uids] that have any, by uid.
  Future<Map<String, WordProgress>> progressForUids(
    Iterable<String> uids,
  ) async {
    final wanted = uids.toSet().toList();
    final result = <String, WordProgress>{};
    final db = await _db;
    // SQLite allows 999 variables per statement.
    for (var start = 0; start < wanted.length; start += 500) {
      final chunk = wanted.sublist(start, min(start + 500, wanted.length));
      final marks = List.filled(chunk.length, '?').join(',');
      final rows = await db.rawQuery(
        'SELECT * FROM word_progress WHERE uid IN ($marks)',
        chunk,
      );
      for (final row in rows) {
        final progress = WordProgress.fromMap(row);
        result[progress.uid] = progress;
      }
    }
    return result;
  }

  /// Applies [result] to the word, saves it and logs the event. Returns the
  /// new progress, or `null` when nothing changed.
  Future<WordProgress?> record(
    String uid,
    ReviewResult result, {
    required String source,
    String? module,
    int? textId,
    int? latencyMs,
    DateTime? now,
  }) async {
    final when = now ?? DateTime.now();
    final db = await _db;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'word_progress',
        where: 'uid = ?',
        whereArgs: [uid],
        limit: 1,
      );
      final before = rows.isEmpty ? null : WordProgress.fromMap(rows.first);
      final after = ProgressScheduler.apply(before, uid, result, when);
      if (after == null) return null;
      await txn.insert(
        'word_progress',
        after.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert('review_events', {
        'uid': uid,
        'at': when.toIso8601String(),
        'source': source,
        'result': result.name,
        'module': module,
        'text_id': textId,
        'latency_ms': latencyMs,
        'prev_json': before == null ? null : jsonEncode(before.toMap()),
      });
      return after;
    });
  }

  /// Default `ReviewRecorder` of the quiz: keeps the old per-word counters
  /// and also updates the spaced-repetition progress.
  Future<void> recordQuiz(int vocabId, bool correct) async {
    await DatabaseHelper.instance.updateReviewStats(vocabId, correct);
    final db = await _db;
    final rows = await db.query(
      'vocabularies',
      columns: ['uid'],
      where: 'id = ?',
      whereArgs: [vocabId],
      limit: 1,
    );
    final uid = rows.isEmpty ? null : rows.first['uid'] as String?;
    if (uid == null) return;
    await record(
      uid,
      correct ? ReviewResult.pass : ReviewResult.fail,
      source: sourceQuiz,
    );
  }

  /// Takes back the latest failed [source] event of the word (for example
  /// "I actually knew it") and restores the progress from before it.
  Future<bool> undoLastFail(
    String uid, {
    String source = sourceReading,
    int? textId,
  }) async {
    final db = await _db;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'review_events',
        where: textId == null
            ? 'uid = ? AND source = ? AND result = ?'
            : 'uid = ? AND source = ? AND result = ? AND text_id = ?',
        whereArgs: [
          uid,
          source,
          ReviewResult.fail.name,
          if (textId != null) textId,
        ],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (rows.isEmpty) return false;
      final event = rows.first;
      await txn.delete(
        'review_events',
        where: 'id = ?',
        whereArgs: [event['id']],
      );
      final previous = event['prev_json'] as String?;
      if (previous == null) {
        await txn.delete('word_progress', where: 'uid = ?', whereArgs: [uid]);
      } else {
        final before = WordProgress.fromMap(
          jsonDecode(previous) as Map<String, Object?>,
        );
        await txn.insert(
          'word_progress',
          before.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return true;
    });
  }

  Future<ProgressSummary> summary({DateTime? now}) async {
    final db = await _db;
    final when = (now ?? DateTime.now()).toIso8601String();
    final rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN box <= 1 THEN 1 ELSE 0 END), 0) AS weak,
        COALESCE(SUM(CASE WHEN box >= 2 AND box <= 4 THEN 1 ELSE 0 END), 0) AS learning,
        COALESCE(SUM(CASE WHEN box >= 5 THEN 1 ELSE 0 END), 0) AS strong,
        COALESCE(SUM(CASE WHEN box >= 2 AND due_at <= ? THEN 1 ELSE 0 END), 0) AS due,
        COALESCE(SUM(is_leech), 0) AS leeches
      FROM word_progress
    ''',
      [when],
    );
    final row = rows.first;
    return ProgressSummary(
      weak: row['weak'] as int,
      due: row['due'] as int,
      learning: row['learning'] as int,
      strong: row['strong'] as int,
      leeches: row['leeches'] as int,
    );
  }

  /// Words for a "Kata Lemah" session: weak words first, then words due for
  /// review, then new words from the learner's libraries (or, with no
  /// libraries, from TOCFL A1/A2).
  Future<List<Vocabulary>> weakSessionVocabulary({
    required int limit,
    DateTime? now,
    Random? random,
  }) async {
    final db = await _db;
    final when = (now ?? DateTime.now()).toIso8601String();
    final weakRows = await db.rawQuery(
      '''
      SELECT v.* FROM word_progress p JOIN vocabularies v ON v.uid = p.uid
      WHERE p.box <= 1
      ORDER BY p.box ASC, p.fail_count DESC, p.due_at ASC
      LIMIT ?
    ''',
      [limit],
    );
    final dueRows = await db.rawQuery(
      '''
      SELECT v.* FROM word_progress p JOIN vocabularies v ON v.uid = p.uid
      WHERE p.box >= 2 AND p.due_at <= ?
      ORDER BY p.due_at ASC
      LIMIT ?
    ''',
      [when, limit],
    );
    final freshRows = await db.rawQuery(
      '''
      SELECT v.* FROM vocabularies v
      WHERE v.uid IS NOT NULL
        AND v.uid NOT IN (SELECT uid FROM word_progress)
        AND v.id IN (SELECT vocab_id FROM library_vocab_items)
      ORDER BY RANDOM()
      LIMIT ?
    ''',
      [limit],
    );
    var fresh = freshRows.map(Vocabulary.fromMap).toList();
    if (fresh.isEmpty) {
      final fallback = await db.rawQuery(
        '''
        SELECT v.* FROM vocabularies v
        WHERE v.uid IS NOT NULL
          AND v.uid NOT IN (SELECT uid FROM word_progress)
          AND v.category IN ('TOCFL A1', 'TOCFL A2')
        ORDER BY RANDOM()
        LIMIT ?
      ''',
        [limit],
      );
      fresh = fallback.map(Vocabulary.fromMap).toList();
    }
    return WeakSessionPlanner.plan<Vocabulary>(
      weak: weakRows.map(Vocabulary.fromMap).toList(),
      due: dueRows.map(Vocabulary.fromMap).toList(),
      fresh: fresh,
      limit: limit,
      keyOf: (vocab) => vocab.uid ?? vocab.id ?? vocab.hanzi,
      random: random,
    );
  }
}
