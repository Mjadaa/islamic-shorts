import 'dart:convert';
import 'dart:io';

import 'aladhan.dart';
import 'models.dart';

/// Prayer times from Aladhan, cached per month on disk so they work offline.
/// Corrections (official timetable) and the user's offsets are applied on read.
class PrayerRepo {
  PrayerRepo(this.api, this.dir, {this.method, this.corrections = const {}, this.userOffsets = const {}});

  final Aladhan api;
  final Directory dir;
  final int? method;
  final Map<Prayer, int> corrections;
  final Map<Prayer, int> userOffsets;

  File _file(int y, int m, PrayerLocation loc) =>
      File('${dir.path}${Platform.pathSeparator}prayer-$y-${m.toString().padLeft(2, '0')}-${loc.key}-${method ?? 'auto'}.json');

  /// Fetches the current and next month when missing. Network errors are ignored (cache stays).
  Future<void> ensureCached(DateTime now, PrayerLocation loc) async {
    await dir.create(recursive: true);
    final next = DateTime(now.year, now.month + 1);
    for (final (y, m) in [(now.year, now.month), (next.year, next.month)]) {
      final f = _file(y, m, loc);
      if (await _readable(f)) continue;
      try {
        // write to a temp file and rename, so a kill mid-write never leaves a broken cache
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(await api.raw(y, m, loc, method: method)));
        await tmp.rename(f.path);
      } catch (_) {
        // offline: try again next time
      }
    }
  }

  /// A cache file that exists but can't be parsed is deleted, so it gets refetched.
  Future<bool> _readable(File f) async => await _parse(f) != null;

  Future<MonthResult?> _parse(File f) async {
    if (!await f.exists()) return null;
    try {
      return Aladhan.parseMonth(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      await f.delete();
      return null;
    }
  }

  Future<MonthResult?> _month(int y, int m, PrayerLocation loc) => _parse(_file(y, m, loc));

  /// All cached days from [from]'s month onward (this month + next), corrected.
  Future<List<PrayerDay>> days(DateTime from, PrayerLocation loc) async {
    final next = DateTime(from.year, from.month + 1);
    final out = <DateTime, PrayerDay>{};
    for (final (y, m) in [(from.year, from.month), (next.year, next.month)]) {
      for (final d in (await _month(y, m, loc))?.days ?? const <PrayerDay>[]) {
        out[d.date] = applyOffsets(d, corrections, userOffsets);
      }
    }
    return out.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  Future<PrayerDay?> day(DateTime date, PrayerLocation loc) async {
    for (final d in await days(date, loc)) {
      if (d.date == DateTime(date.year, date.month, date.day)) return d;
    }
    return null;
  }

  /// The next prayer with an adhan (sunrise excluded) after [now]; null when nothing is cached.
  Future<(Prayer, DateTime)?> next(DateTime now, PrayerLocation loc) async {
    final local = now.toLocal();
    for (final d in await days(DateTime(local.year, local.month), loc)) {
      for (final p in adhanPrayers) {
        final t = d.times[p]!;
        if (t.isAfter(now)) return (p, t);
      }
    }
    return null;
  }

  Future<String?> methodName(DateTime now, PrayerLocation loc) async => (await _month(now.year, now.month, loc))?.methodName;
}
