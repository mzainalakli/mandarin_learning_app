import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:mandarin_app/services/weak_session_planner.dart';

List<String> _plan(
  List<String> weak,
  List<String> due,
  List<String> fresh,
  int limit,
) => WeakSessionPlanner.plan<String>(
  weak: weak,
  due: due,
  fresh: fresh,
  limit: limit,
  keyOf: (s) => s,
  random: Random(1),
);

List<String> _names(String prefix, int n) => [
  for (var i = 0; i < n; i++) '$prefix$i',
];

void main() {
  test('mixes about 60% weak, 30% due and 10% new', () {
    final result = _plan(_names('w', 50), _names('d', 50), _names('n', 50), 20);
    expect(result, hasLength(20));
    expect(result.where((s) => s.startsWith('w')).length, 12);
    expect(result.where((s) => s.startsWith('d')).length, 6);
    expect(result.where((s) => s.startsWith('n')).length, 2);
  });

  test('a short bucket lends its quota to the others', () {
    final result = _plan(_names('w', 3), _names('d', 50), _names('n', 50), 20);
    expect(result, hasLength(20));
    expect(result.where((s) => s.startsWith('w')).length, 3);
  });

  test('returns fewer words when there are not enough', () {
    final result = _plan(_names('w', 2), [], _names('n', 1), 20);
    expect(result, hasLength(3));
  });

  test('a word listed twice appears once', () {
    final result = _plan(['a', 'b'], ['b', 'c'], ['a'], 10);
    expect(result.toSet(), {'a', 'b', 'c'});
    expect(result, hasLength(3));
  });

  test('limit of zero gives nothing', () {
    expect(_plan(['a'], ['b'], ['c'], 0), isEmpty);
  });
}
