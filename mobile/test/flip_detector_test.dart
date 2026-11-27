import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_shorts/adhan/flip_detector.dart';

Stream<(DateTime, double)> readings(List<(int ms, double z)> r) =>
    Stream.fromIterable([for (final (ms, z) in r) (DateTime(2026).add(Duration(milliseconds: ms)), z)]);

void main() {
  test('sustained face-down fires once', () async {
    final hits = await flips(readings([(0, 9.8), (100, -9.5), (300, -9.6), (500, -9.7), (750, -9.7), (900, -9.8), (1500, -9.8)])).toList();
    expect(hits, hasLength(1));
  });

  test('a brief dip is ignored', () async {
    final hits = await flips(readings([(0, 9.8), (100, -9.5), (300, -9.6), (400, 2.0), (500, 9.8), (900, 9.8)])).toList();
    expect(hits, isEmpty);
  });

  test('lying flat face-up never fires', () async {
    final hits = await flips(readings([for (var i = 0; i < 30; i++) (i * 100, 9.8)])).toList();
    expect(hits, isEmpty);
  });

  test('a phone already lying face-down when the adhan starts does not stop it', () async {
    final hits = await flips(readings([(0, -9.8), (300, -9.8), (700, -9.8), (1200, -9.7)])).toList();
    expect(hits, isEmpty);
  });

  test('picked up then put face-down → fires', () async {
    final hits = await flips(readings([(0, -9.8), (300, 3.0), (500, -9.6), (900, -9.7), (1300, -9.8)])).toList();
    expect(hits, hasLength(1));
  });
}
