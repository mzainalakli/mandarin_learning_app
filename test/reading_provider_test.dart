import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mandarin_app/models/reading_text.dart';
import 'package:mandarin_app/models/vocabulary.dart';
import 'package:mandarin_app/providers/reading_provider.dart';
import 'package:mandarin_app/services/database_helper.dart';

void main() {
  sqfliteFfiInit();
  final db = DatabaseHelper.instance;
  late Database raw;
  late ReadingProvider reading;
  late int schoolId;

  Vocabulary word(String hanzi, String pinyin) => Vocabulary(
    hanzi: hanzi,
    traditionalHanzi: hanzi,
    pinyin: pinyin,
    meaning: 'm-$hanzi',
    category: 'TOCFL A1',
  );

  Future<Map<String, Object?>?> progress(int id) async {
    final rows = await raw.query(
      'vocab_progress',
      where: 'vocab_id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : rows.first;
  }

  setUp(() async {
    raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.useDatabaseForTest(raw);
    await db.insertBatch([
      word('我', 'wǒ'),
      word('學校', 'xuéxiào'),
      word('去', 'qù'),
    ]);
    final rows = await raw.query(
      'vocabularies',
      where: 'hanzi = ?',
      whereArgs: ['學校'],
    );
    schoolId = rows.first['id'] as int;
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

  test('tapping a word makes it weak, once per session', () async {
    final school = reading.paragraphs.first[2];
    await reading.tap(school);
    await reading.tap(school);
    expect(reading.isMarked(school), isTrue);
    final events = await raw.query(
      'review_events',
      where: "vocab_id = ? AND module = 'reading'",
      whereArgs: [schoolId],
    );
    expect(events, hasLength(1));
    expect((await progress(schoolId))!['box'], 0);
    expect(await db.getWeakestIds(limit: 10), contains(schoolId));
  });

  test('"I actually knew it" takes the mark back', () async {
    final school = reading.paragraphs.first[2];
    await reading.tap(school);
    await reading.toggleMark(school);
    expect(reading.isMarked(school), isFalse);
    expect(await progress(schoolId), isNull);
    expect(await raw.query('review_events'), isEmpty);
  });

  test('finish counts tapped and other words', () async {
    await reading.tap(reading.paragraphs.first[2]);
    final summary = reading.finish();
    expect(summary.marked, 1);
    expect(summary.reviewed, 2);
  });

  test('editing a text you added changes its title and body', () async {
    await reading.importText(title: 'lama', body: '我去學校。');
    final id = (await db.getReadingTexts()).single.id!;
    await reading.updateText(id, title: '  baru  ', body: '我去。');
    final saved = (await db.getReadingTexts()).single;
    expect(saved.id, id);
    expect(saved.title, 'baru');
    expect(saved.body, '我去。');
  });

  test('a bundled text cannot be edited', () async {
    final id = await db.insertReadingText(
      const ReadingText(
        title: 'bawaan',
        body: '我去。',
        source: ReadingText.bundledSource,
      ),
    );
    final changed = await db.updateReadingText(id, title: 'x', body: 'y');
    expect(changed, 0);
    expect((await db.getReadingTexts()).single.title, 'bawaan');
  });
}
