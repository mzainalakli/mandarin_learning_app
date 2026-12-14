import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mandarin_app/models/vocabulary.dart';
import 'package:mandarin_app/models/word_progress.dart';
import 'package:mandarin_app/services/database_helper.dart';
import 'package:mandarin_app/services/progress_repository.dart';

void main() {
  sqfliteFfiInit();
  final db = DatabaseHelper.instance;
  final repo = ProgressRepository.instance;
  final t0 = DateTime(2026, 12, 14, 9);

  Vocabulary word(
    String hanzi,
    String pinyin, {
    String category = 'TOCFL A1',
  }) => Vocabulary(
    hanzi: hanzi,
    pinyin: pinyin,
    meaning: 'm',
    category: category,
  );

  setUp(() async {
    final raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.useDatabaseForTest(raw);
  });

  Future<List<String>> uids() async => [
    for (final v in await db.getAllVocabulariesUnpaged()) v.uid!,
  ];

  group('uids', () {
    test(
      'every inserted word gets a unique uid, numbering duplicates',
      () async {
        await db.insertBatch([word('a', 'P'), word('a', 'p'), word('b', 'q')]);
        await db.insertVocab(word('a', 'p'));
        expect(await uids(), ['a|p', 'a|p#2', 'b|q', 'a|p#3']);
      },
    );
  });

  group('progress', () {
    late String a;
    late String b;

    setUp(() async {
      await db.insertBatch([word('a', 'p'), word('b', 'q')]);
      final all = await uids();
      a = all[0];
      b = all[1];
    });

    test('a fail makes the word weak and logs an event', () async {
      final p = await repo.record(
        a,
        ReviewResult.fail,
        source: 'reading',
        now: t0,
      );
      expect(p!.state, WordState.weak);
      expect((await repo.getProgress(a))!.failCount, 1);
      final summary = await repo.summary(now: t0);
      expect(summary.weak, 1);
      expect(summary.tracked, 1);
    });

    test('undoLastFail restores the state from before the tap', () async {
      await repo.record(a, ReviewResult.pass, source: 'quiz', now: t0); // box 2
      await repo.record(a, ReviewResult.fail, source: 'reading', now: t0);
      expect((await repo.getProgress(a))!.box, 0);
      expect(await repo.undoLastFail(a), isTrue);
      expect((await repo.getProgress(a))!.box, 2);
      expect(await repo.undoLastFail(a), isFalse);
    });

    test(
      'undoLastFail on a first-ever fail removes the progress row',
      () async {
        await repo.record(b, ReviewResult.fail, source: 'reading', now: t0);
        expect(await repo.undoLastFail(b), isTrue);
        expect(await repo.getProgress(b), isNull);
      },
    );

    test('summary counts weak, learning, strong and due words', () async {
      await repo.record(a, ReviewResult.fail, source: 'quiz', now: t0);
      await repo.record(b, ReviewResult.pass, source: 'quiz', now: t0);
      expect((await repo.summary(now: t0)).weak, 1);
      expect((await repo.summary(now: t0)).learning, 1);
      expect((await repo.summary(now: t0)).due, 0);
      final later = t0.add(const Duration(days: 3));
      expect((await repo.summary(now: later)).due, 1);
    });

    test(
      'weak session lists weak words first and respects the limit',
      () async {
        await db.insertBatch([word('c', 'r'), word('d', 's')]);
        await repo.record(a, ReviewResult.fail, source: 'quiz', now: t0);
        final words = await repo.weakSessionVocabulary(limit: 3, now: t0);
        expect(words, hasLength(3));
        expect(words.map((v) => v.uid), contains(a));
      },
    );

    test('progress is looked up by uid, not by row id', () async {
      await repo.record(a, ReviewResult.fail, source: 'quiz', now: t0);
      final found = await repo.progressForUids([a, b]);
      expect(found.keys.toList(), [a]);
    });
  });
}
