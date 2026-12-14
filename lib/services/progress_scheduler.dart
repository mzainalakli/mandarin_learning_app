import '../models/word_progress.dart';

/// Pure spaced-repetition rules (Leitner boxes). No I/O, so it is easy to
/// test: pass the clock in as [now].
class ProgressScheduler {
  const ProgressScheduler._();

  /// Days until the next review for boxes 0..6.
  static const intervalDays = [0, 1, 2, 4, 7, 14, 30];
  static const maxBox = 6;

  /// Fails since the word last became strong before it counts as a leech.
  static const leechLapses = 4;

  /// A fail this soon after another fail (box 0) is the same lapse: a
  /// flashcard session may send a word to "Review Later" several times.
  static const repeatFailWindow = Duration(minutes: 30);

  /// Half-passes that add up to one pass.
  static const softPassesPerPass = 2;

  /// Returns the progress after [result], or `null` when nothing changes
  /// (a [ReviewResult.softPass] on a word that has no progress yet).
  static WordProgress? apply(
    WordProgress? current,
    String uid,
    ReviewResult result,
    DateTime now,
  ) {
    switch (result) {
      case ReviewResult.fail:
        return _fail(current, uid, now);
      case ReviewResult.pass:
        return _pass(current, uid, now);
      case ReviewResult.softPass:
        if (current == null) return null;
        final soft = current.softCount + 1;
        if (soft >= softPassesPerPass) return _pass(current, uid, now);
        return current.copyWith(softCount: soft, lastResultAt: now);
    }
  }

  static WordProgress _fail(WordProgress? current, String uid, DateTime now) {
    final lastResult = current?.lastResultAt;
    final repeat =
        current != null &&
        current.box == 0 &&
        lastResult != null &&
        now.difference(lastResult) < repeatFailWindow;
    final lapses = (current?.lapses ?? 0) + (repeat ? 0 : 1);
    return WordProgress(
      uid: uid,
      box: 0,
      failCount: (current?.failCount ?? 0) + 1,
      passCount: current?.passCount ?? 0,
      streak: 0,
      lapses: lapses,
      softCount: 0,
      dueAt: now,
      lastResultAt: now,
      weakSince: current != null && current.state == WordState.weak
          ? (current.weakSince ?? now)
          : now,
      isLeech: lapses >= leechLapses,
    );
  }

  static WordProgress _pass(WordProgress? current, String uid, DateTime now) {
    // A word seen for the first time and answered right starts in box 2.
    final box = current == null ? 2 : _clampBox(current.box + 1);
    final strong = box >= 5;
    return WordProgress(
      uid: uid,
      box: box,
      failCount: current?.failCount ?? 0,
      passCount: (current?.passCount ?? 0) + 1,
      streak: (current?.streak ?? 0) + 1,
      lapses: strong ? 0 : (current?.lapses ?? 0),
      softCount: 0,
      dueAt: now.add(Duration(days: intervalDays[box])),
      lastResultAt: now,
      weakSince: box >= 2 ? null : current?.weakSince,
      isLeech: strong ? false : (current?.isLeech ?? false),
    );
  }

  static int _clampBox(int box) => box > maxBox ? maxBox : box;
}
