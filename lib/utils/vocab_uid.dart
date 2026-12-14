/// Stable identity for a vocabulary row.
///
/// The autoincrement `id` changes whenever the table is re-seeded, so
/// anything that must outlive a re-seed (learning progress, history) is
/// keyed on this `uid` instead: `<hanzi shown to the learner>|<pinyin>`.
String vocabUidBase({
  required String hanzi,
  String? traditionalHanzi,
  required String pinyin,
}) {
  final traditional = traditionalHanzi?.trim();
  final word = (traditional == null || traditional.isEmpty)
      ? hanzi.trim()
      : traditional;
  return '$word|${pinyin.trim().toLowerCase()}';
}

/// Hands out unique uids. Two rows with the same hanzi and pinyin get
/// `base`, `base#2`, `base#3`, ... in the order they are allocated, which
/// is deterministic as long as rows are allocated in a stable order.
class UidAllocator {
  UidAllocator([Iterable<String> existing = const []]) : _used = {...existing};

  final Set<String> _used;

  String allocate(String base) {
    if (_used.add(base)) return base;
    var n = 2;
    while (!_used.add('$base#$n')) {
      n++;
    }
    return '$base#$n';
  }
}
