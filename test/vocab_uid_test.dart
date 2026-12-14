import 'package:flutter_test/flutter_test.dart';

import 'package:mandarin_app/utils/vocab_uid.dart';

void main() {
  test('uid uses the traditional form and lower-cased pinyin', () {
    expect(
      vocabUidBase(hanzi: '书', traditionalHanzi: '書', pinyin: 'Shū'),
      '書|shū',
    );
  });

  test('uid falls back to hanzi when there is no traditional form', () {
    expect(
      vocabUidBase(hanzi: '一', traditionalHanzi: '  ', pinyin: 'yī'),
      '一|yī',
    );
    expect(vocabUidBase(hanzi: '一', pinyin: ' yī '), '一|yī');
  });

  test('allocator numbers duplicates in allocation order', () {
    final allocator = UidAllocator();
    expect(allocator.allocate('a|b'), 'a|b');
    expect(allocator.allocate('a|b'), 'a|b#2');
    expect(allocator.allocate('a|b'), 'a|b#3');
    expect(allocator.allocate('c|d'), 'c|d');
  });

  test('allocator respects uids that already exist', () {
    final allocator = UidAllocator(['a|b', 'a|b#2']);
    expect(allocator.allocate('a|b'), 'a|b#3');
  });

  test('the same rows in the same order always get the same uids', () {
    List<String> run() {
      final allocator = UidAllocator();
      return [
        for (final base in ['x|1', 'y|2', 'x|1', 'x|1'])
          allocator.allocate(base),
      ];
    }

    expect(run(), run());
    expect(run(), ['x|1', 'y|2', 'x|1#2', 'x|1#3']);
  });
}
