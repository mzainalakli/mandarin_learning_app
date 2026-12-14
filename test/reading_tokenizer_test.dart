import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:mandarin_app/models/reading_text.dart';
import 'package:mandarin_app/models/vocabulary.dart';
import 'package:mandarin_app/services/reading_tokenizer.dart';

Vocabulary _v(
  int id,
  String trad,
  String pinyin, {
  String category = 'TOCFL A1',
}) => Vocabulary(
  id: id,
  hanzi: trad,
  traditionalHanzi: trad,
  pinyin: pinyin,
  meaning: 'm$id',
  category: category,
);

// The app gives rows without a category a band from their position.
String _band(int rowIndex) => rowIndex < 446
    ? 'TOCFL A1'
    : rowIndex < 894
    ? 'TOCFL A2'
    : rowIndex < 1376
    ? 'TOCFL B1'
    : rowIndex < 4376
    ? 'TOCFL B2'
    : rowIndex < 9376
    ? 'TOCFL C1'
    : 'TOCFL C2';

List<String> _texts(List<ReadingToken> tokens) => [
  for (final t in tokens) t.text,
];

void main() {
  group('tokenizer', () {
    final tokenizer = ReadingTokenizer([
      _v(1, '我', 'wǒ'),
      _v(2, '們', 'men'),
      _v(3, '我們', 'wǒmen'),
      _v(4, '學', 'xué'),
      _v(5, '校', 'xiào'),
      _v(6, '學校', 'xuéxiào'),
      _v(7, '去', 'qù'),
      _v(8, '等', 'děng', category: 'TOCFL B1'),
      _v(9, '等', 'děng', category: 'TOCFL A1'),
    ]);

    test('prefers the longest dictionary word', () {
      expect(_texts(tokenizer.tokenize('我們去學校')), ['我們', '去', '學校']);
    });

    test('keeps punctuation and unknown characters as plain text', () {
      final tokens = tokenizer.tokenize('我們，去！！學校abc');
      expect(_texts(tokens), ['我們', '，', '去', '！！', '學校', 'abc']);
      expect(tokens.where((t) => t.isWord).length, 3);
      expect(tokens[1].isWord, isFalse);
    });

    test('lists homographs lowest TOCFL band first', () {
      final token = tokenizer.tokenize('等').single;
      expect(token.senses.map((s) => s.id).toList(), [9, 8]);
    });

    test('the pieces always add up to the original text', () {
      const text = '我們去學校，等一等。';
      expect(_texts(tokenizer.tokenize(text)).join(), text);
    });

    test('picks the common words over a rare longer one', () {
      final t = ReadingTokenizer([
        _v(1, '下', 'xià'),
        _v(2, '次', 'cì'),
        _v(3, '要', 'yào'),
        _v(4, '次要', 'cìyào', category: 'TOCFL C2'),
        _v(5, '小心', 'xiǎoxīn', category: 'TOCFL B1'),
        _v(6, '小', 'xiǎo'),
        _v(7, '心', 'xīn'),
      ]);
      expect(_texts(t.tokenize('下次要小心')), ['下', '次', '要', '小心']);
    });

    test('a word from the learner\'s library wins over the common split', () {
      final words = [
        _v(1, '休', 'xiū', category: 'TOCFL C1'),
        _v(2, '想', 'xiǎng'),
        _v(3, '休想', 'xiūxiǎng', category: 'TOCFL C2'),
      ];
      expect(
        _texts(ReadingTokenizer(words, preferredIds: {3}).tokenize('休想')),
        ['休想'],
      );
    });

    test('library senses are listed first', () {
      final t = ReadingTokenizer(
        [
          _v(1, '等', 'děng', category: 'TOCFL A1'),
          _v(2, '等', 'děng', category: 'TOCFL B1'),
        ],
        preferredIds: {2},
      );
      expect(t.tokenize('等').single.senses.map((s) => s.id).toList(), [2, 1]);
    });

    test('empty text gives no tokens', () {
      expect(tokenizer.tokenize(''), isEmpty);
    });
  });

  group('bundled readings with the real vocabulary', () {
    // Parses the bundled CSV (quoted fields allowed) without extra packages.
    List<List<String>> parseCsv(String text) {
      final rows = <List<String>>[];
      var row = <String>[];
      final field = StringBuffer();
      var quoted = false;
      for (var i = 0; i < text.length; i++) {
        final c = text[i];
        if (quoted) {
          if (c == '"' && i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else if (c == '"') {
            quoted = false;
          } else {
            field.write(c);
          }
        } else if (c == '"') {
          quoted = true;
        } else if (c == ',') {
          row.add(field.toString());
          field.clear();
        } else if (c == '\n' || c == '\r') {
          if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
          row.add(field.toString());
          field.clear();
          if (row.any((f) => f.isNotEmpty)) rows.add(row);
          row = <String>[];
        } else {
          field.write(c);
        }
      }
      if (field.isNotEmpty || row.isNotEmpty) {
        row.add(field.toString());
        rows.add(row);
      }
      return rows;
    }

    late ReadingTokenizer tokenizer;
    late List<ReadingText> readings;

    setUp(() {
      final rows = parseCsv(
        File('assets/data/mandarin_vocabulary.csv').readAsStringSync(),
      );
      final head = rows.first.map((h) => h.trim().toLowerCase()).toList();
      int col(String n) => head.indexOf(n);
      final vocabs = <Vocabulary>[
        for (var i = 1; i < rows.length; i++)
          Vocabulary(
            id: i,
            hanzi: rows[i][col('hanzi')],
            traditionalHanzi: rows[i][col('traditionalhanzi')],
            pinyin: rows[i][col('pinyin')],
            meaning: rows[i][col('meaning')],
            category: _band(i - 1),
          ),
      ];
      tokenizer = ReadingTokenizer(vocabs);
      final json = jsonDecode(
        File('assets/data/readings.json').readAsStringSync(),
      ) as List;
      readings = [
        for (final item in json)
          ReadingText(
            title: item['title'] as String,
            body: item['body'] as String,
            level: item['level'] as String,
            source: ReadingText.bundledSource,
          ),
      ];
    });

    test('there are seven bundled stories with paragraphs', () {
      expect(readings, hasLength(7));
      for (final r in readings) {
        expect(r.paragraphs, isNotEmpty);
      }
    });

    test('tokens rebuild each story exactly', () {
      for (final r in readings) {
        for (final p in r.paragraphs) {
          expect(_texts(tokenizer.tokenize(p)).join(), p);
        }
      }
    });

    test('most Hanzi in a story are covered by a dictionary word', () {
      var hanzi = 0;
      var covered = 0;
      final han = RegExp(r'[一-鿿]');
      for (final r in readings) {
        for (final t in tokenizer.tokenize(r.body)) {
          final n = han.allMatches(t.text).length;
          hanzi += n;
          if (t.isWord) covered += n;
        }
      }
      expect(covered / hanzi, greaterThan(0.9));
    });
  });
}
