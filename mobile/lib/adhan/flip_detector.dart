/// Detects the phone being turned face-down: the accelerometer's z-axis reads about
/// −9.8 m/s² when the screen faces the table. Fires once after it stays below
/// [threshold] for [hold].
Stream<void> flips(
  Stream<(DateTime, double)> zReadings, {
  double threshold = -8,
  Duration hold = const Duration(milliseconds: 600),
}) async* {
  DateTime? since;
  await for (final (t, z) in zReadings) {
    if (z < threshold) {
      since ??= t;
      if (t.difference(since) >= hold) {
        yield null;
        return;
      }
    } else {
      since = null;
    }
  }
}
