/// Detects the phone being turned face-down: the accelerometer's z-axis reads about
/// −9.8 m/s² when the screen faces the table. Fires once after it stays below
/// [threshold] for [hold], and only after the phone was first seen not face-down.
Stream<void> flips(
  Stream<(DateTime, double)> zReadings, {
  double threshold = -8,
  Duration hold = const Duration(milliseconds: 600),
}) async* {
  DateTime? since;
  var armed = false; // only a change to face-down counts: a phone already lying face-down is not a flip
  await for (final (t, z) in zReadings) {
    if (!armed) {
      armed = z >= threshold;
      continue;
    }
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
