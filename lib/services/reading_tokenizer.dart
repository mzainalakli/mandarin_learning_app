import '../models/vocabulary.dart';

/// One piece of a passage: a dictionary word (with every sense that shares
/// its spelling) or plain text (punctuation, unknown characters).
class ReadingToken {
  const ReadingToken(this.text, [this.senses = const []]);

  final String text;

  /// Entries spelled exactly like [text]. Entries from the learner's own
  /// libraries come first, then the lowest TOCFL band first. Empty for plain
  /// text.
  final List<Vocabulary> senses;

  bool get isWord => senses.isNotEmpty;
}

/// Splits Chinese text into dictionary words.
///
/// Greedy longest-match goes wrong on text like 下次要小心 (it picks the rare
/// word 次要). Instead this finds the cheapest split: common words (low TOCFL
/// band) cost little, rare words cost more, and words from the learner's own
/// libraries ([preferredIds]) cost least. A character that is in no word
/// costs most of all, so it is only left over when nothing else fits.
class ReadingTokenizer {
  ReadingTokenizer(
    Iterable<Vocabulary> vocabularies, {
    Set<int> preferredIds = const {},
  }) {
    final byWord = <String, List<Vocabulary>>{};
    for (final vocab in vocabularies) {
      final word = vocab.displayHanzi.trim();
      if (word.isEmpty) continue;
      byWord.putIfAbsent(word, () => []).add(vocab);
    }
    final cost = <String, double>{};
    var longest = 1;
    byWord.forEach((word, senses) {
      senses.sort((a, b) {
        final pa = preferredIds.contains(a.id) ? 0 : 1;
        final pb = preferredIds.contains(b.id) ? 0 : 1;
        if (pa != pb) return pa.compareTo(pb);
        final byBand = _band(a).compareTo(_band(b));
        return byBand != 0 ? byBand : (a.id ?? 0).compareTo(b.id ?? 0);
      });
      cost[word] = preferredIds.contains(senses.first.id)
          ? preferredCost
          : _bandCost[_band(senses.first)];
      if (word.length > longest) longest = word.length;
    });
    _byWord = byWord;
    _cost = cost;
    _maxLength = longest > maxWordLength ? maxWordLength : longest;
  }

  /// Longer entries (phrases, patterns) are never matched.
  static const maxWordLength = 8;

  /// Cost of a word from the learner's libraries.
  static const preferredCost = 0.6;

  /// Cost per TOCFL band A1..C2, then bands that are not recognised.
  static const _bandCost = [1.0, 1.1, 1.3, 1.8, 2.3, 2.8, 3.0];

  /// A Chinese character that is in no word.
  static const _unknownCost = 4.0;

  late final Map<String, List<Vocabulary>> _byWord;
  late final Map<String, double> _cost;
  late final int _maxLength;

  static int _band(Vocabulary vocab) {
    final index = Vocabulary.tocflCategories.indexOf(vocab.category);
    return index < 0 ? Vocabulary.tocflCategories.length : index;
  }

  static bool _isHan(int codeUnit) => codeUnit >= 0x4e00 && codeUnit <= 0x9fff;

  List<ReadingToken> tokenize(String text) {
    final n = text.length;
    if (n == 0) return [];
    // best[i] = cheapest cost to split text[0..i); step[i] = length of the
    // last piece in that split (a word, or 1 for a character left over).
    final best = List<double>.filled(n + 1, double.infinity);
    final step = List<int>.filled(n + 1, 1);
    best[0] = 0;
    for (var i = 0; i < n; i++) {
      final base = best[i];
      final leftOver = base + (_isHan(text.codeUnitAt(i)) ? _unknownCost : 0.1);
      if (leftOver < best[i + 1]) {
        best[i + 1] = leftOver;
        step[i + 1] = 1;
      }
      final room = n - i;
      final longest = room < _maxLength ? room : _maxLength;
      for (var length = 1; length <= longest; length++) {
        final word = text.substring(i, i + length);
        final cost = _cost[word];
        if (cost == null) continue;
        final total = base + cost;
        if (total < best[i + length]) {
          best[i + length] = total;
          step[i + length] = length;
        }
      }
    }

    final pieces = <String>[];
    for (var end = n; end > 0;) {
      pieces.add(text.substring(end - step[end], end));
      end -= step[end];
    }

    final tokens = <ReadingToken>[];
    final plain = StringBuffer();
    void flushPlain() {
      if (plain.isEmpty) return;
      tokens.add(ReadingToken(plain.toString()));
      plain.clear();
    }

    for (final piece in pieces.reversed) {
      final senses = _byWord[piece];
      if (senses == null) {
        plain.write(piece);
      } else {
        flushPlain();
        tokens.add(ReadingToken(piece, senses));
      }
    }
    flushPlain();
    return tokens;
  }
}
