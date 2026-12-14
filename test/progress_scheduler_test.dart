import 'package:flutter_test/flutter_test.dart';

import 'package:mandarin_app/models/word_progress.dart';
import 'package:mandarin_app/services/progress_scheduler.dart';

final _t0 = DateTime(2026, 12, 14, 9);

WordProgress _apply(WordProgress? p, ReviewResult r, [DateTime? now]) =>
    ProgressScheduler.apply(p, 'w', r, now ?? _t0)!;

void main() {
  group('fail', () {
    test('a first fail makes a weak word due right now', () {
      final p = _apply(null, ReviewResult.fail);
      expect(p.state, WordState.weak);
      expect(p.box, 0);
      expect(p.failCount, 1);
      expect(p.dueAt, _t0);
      expect(p.weakSince, _t0);
    });

    test('a fail sends a strong word back to box 0', () {
      var p = _apply(null, ReviewResult.pass); // box 2
      for (var i = 0; i < 3; i++) {
        p = _apply(p, ReviewResult.pass);
      }
      expect(p.state, WordState.strong);
      p = _apply(p, ReviewResult.fail);
      expect(p.box, 0);
      expect(p.streak, 0);
      expect(p.state, WordState.weak);
    });

    test('weakSince is kept while the word stays weak', () {
      final first = _apply(null, ReviewResult.fail);
      final later = _t0.add(const Duration(days: 2));
      final again = _apply(first, ReviewResult.fail, later);
      expect(again.weakSince, _t0);
      expect(again.failCount, 2);
    });

    test('four fails before the word gets strong make a leech', () {
      WordProgress? p;
      var now = _t0;
      for (var i = 0; i < 3; i++) {
        p = _apply(p, ReviewResult.fail, now);
        now = now.add(const Duration(days: 1));
      }
      expect(p!.isLeech, isFalse);
      p = _apply(p, ReviewResult.fail, now);
      expect(p.isLeech, isTrue);
    });

    test('repeated fails within one session count as a single lapse', () {
      WordProgress? p;
      for (var i = 0; i < 6; i++) {
        p = _apply(p, ReviewResult.fail, _t0.add(Duration(minutes: i * 3)));
      }
      expect(p!.lapses, 1);
      expect(p.failCount, 6);
      expect(p.isLeech, isFalse);
    });
  });

  group('pass', () {
    test('a new word answered right starts in box 2 (learning)', () {
      final p = _apply(null, ReviewResult.pass);
      expect(p.box, 2);
      expect(p.state, WordState.learning);
      expect(p.dueAt, _t0.add(const Duration(days: 2)));
    });

    test('a weak word needs two passes to stop being weak', () {
      var p = _apply(null, ReviewResult.fail);
      p = _apply(p, ReviewResult.pass);
      expect(p.box, 1);
      expect(p.state, WordState.weak);
      expect(p.dueAt, _t0.add(const Duration(days: 1)));
      p = _apply(p, ReviewResult.pass);
      expect(p.box, 2);
      expect(p.state, WordState.learning);
      expect(p.weakSince, isNull);
    });

    test('intervals grow and the box stops at the top', () {
      var p = _apply(null, ReviewResult.pass); // box 2
      final days = <int>[];
      for (var i = 0; i < 6; i++) {
        p = _apply(p, ReviewResult.pass);
        days.add(p.dueAt.difference(_t0).inDays);
      }
      expect(days, [4, 7, 14, 30, 30, 30]);
      expect(p.box, ProgressScheduler.maxBox);
    });

    test('reaching strong clears lapses and the leech flag', () {
      var p = _apply(null, ReviewResult.fail);
      for (var i = 1; i <= 3; i++) {
        p = _apply(p, ReviewResult.fail, _t0.add(Duration(days: i)));
      }
      expect(p.isLeech, isTrue);
      for (var i = 0; i < 5; i++) {
        p = _apply(p, ReviewResult.pass);
      }
      expect(p.state, WordState.strong);
      expect(p.isLeech, isFalse);
      expect(p.lapses, 0);
    });
  });

  group('softPass', () {
    test('does nothing for a word without progress', () {
      expect(
        ProgressScheduler.apply(null, 'w', ReviewResult.softPass, _t0),
        isNull,
      );
    });

    test('two soft passes add up to one pass', () {
      var p = _apply(null, ReviewResult.fail);
      p = _apply(p, ReviewResult.softPass);
      expect(p.box, 0);
      expect(p.softCount, 1);
      p = _apply(p, ReviewResult.softPass);
      expect(p.box, 1);
      expect(p.softCount, 0);
    });

    test('a fail resets the soft-pass counter', () {
      var p = _apply(null, ReviewResult.fail);
      p = _apply(p, ReviewResult.softPass);
      p = _apply(p, ReviewResult.fail);
      expect(p.softCount, 0);
    });
  });

  test('progress survives a round trip through its map form', () {
    var p = _apply(null, ReviewResult.fail);
    p = _apply(p, ReviewResult.pass, _t0.add(const Duration(hours: 1)));
    final copy = WordProgress.fromMap(p.toMap());
    expect(copy.toMap(), p.toMap());
    expect(copy.state, p.state);
  });
}
