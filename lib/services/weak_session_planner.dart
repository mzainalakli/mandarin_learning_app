import 'dart:math';

/// Builds the word list of a "Kata Lemah" session: about 60% weak words,
/// 30% words that are due for review and 10% new words. A bucket that is
/// short lends its quota to the next ones (weak, then due, then new).
class WeakSessionPlanner {
  const WeakSessionPlanner._();

  static const weakShare = 0.6;
  static const dueShare = 0.3;

  static List<T> plan<T>({
    required List<T> weak,
    required List<T> due,
    required List<T> fresh,
    required int limit,
    required Object Function(T item) keyOf,
    Random? random,
  }) {
    if (limit <= 0) return [];
    final rng = random ?? Random();
    final weakQuota = (limit * weakShare).ceil();
    final dueQuota = (limit * dueShare).round();
    final picked = <T>[];
    final seen = <Object>{};

    void take(List<T> source, int quota) {
      for (final item in source) {
        if (quota <= 0 || picked.length >= limit) return;
        if (seen.add(keyOf(item))) {
          picked.add(item);
          quota--;
        }
      }
    }

    take(weak, weakQuota);
    take(due, dueQuota);
    take(fresh, limit - picked.length);
    // Top up from whatever is left, still weak first.
    take(weak, limit - picked.length);
    take(due, limit - picked.length);
    take(fresh, limit - picked.length);
    picked.shuffle(rng);
    return picked;
  }
}
