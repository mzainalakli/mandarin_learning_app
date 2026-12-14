import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mandarin_app/models/reading_text.dart';
import 'package:mandarin_app/models/vocabulary.dart';
import 'package:mandarin_app/models/word_progress.dart';
import 'package:mandarin_app/providers/reading_provider.dart';
import 'package:mandarin_app/services/database_helper.dart';
import 'package:mandarin_app/services/progress_repository.dart';

void main() {
  sqfliteFfiInit();
  final db = DatabaseHelper.instance;
  final repo = ProgressRepository.instance;
  late ReadingProvider reading;
  late String schoolUid;

  Vocabulary word(String hanzi, String pinyin) => Vocabulary(
    hanzi: hanzi,
    traditionalHanzi: hanzi,
    pinyin: pinyin,
    meaning: 'm-$hanzi',
    category: 'TOCFL A1',
  );

  setUp(() async {
    final raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.useDatabaseForTest(raw);
    await db.insertBatch([
      word('我', 'wǒ'),
      word('學校', 'xuéxiào'),
      word('去', 'qù'),
    ]);
    schoolUid = '學校|xuéxiào';
    reading = ReadingProvider();
    await reading.open(
      const ReadingText(id: 1, title: 't', body: '我去學校。\n\n我去。'),
    );
  });

  test('paragraphs are split into word tokens', () {
    expect(reading.paragraphs, hasLength(2));
    final first = reading.paragraphs.first;
    expect(first.map((t) => t.text).toList(), ['我', '去', '學校', '。']);
  });

  test('tapping a word marks it weak, once per session', () async {
    final school = reading.paragraphs.first[2];
    await reading.tap(school);
    await reading.tap(school);
    expect(reading.isMarked(school), isTrue);
    expect((await repo.getProgress(schoolUid))!.failCount, 1);
  });

  test('"I actually knew it" takes the mark back', () async {
    final school = reading.paragraphs.first[2];
    await reading.tap(school);
    await reading.toggleMark(school);
    expect(reading.isMarked(school), isFalse);
    expect(await repo.getProgress(schoolUid), isNull);
  });

  test('finish gives half a pass to weak words read without a tap', () async {
    await repo.record(schoolUid, ReviewResult.fail, source: 'quiz');
    await reading.open(const ReadingText(id: 1, title: 't', body: '我去學校。'));
    final summary = await reading.finish();
    expect(summary.marked, 0);
    expect(summary.reviewed, 1);
    expect((await repo.getProgress(schoolUid))!.softCount, 1);
    await reading.finish(); // second call changes nothing
    expect((await repo.getProgress(schoolUid))!.softCount, 1);
  });
}
