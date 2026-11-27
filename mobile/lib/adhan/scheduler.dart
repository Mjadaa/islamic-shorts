import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../prayer/models.dart';
import '../prayer/prayer_settings.dart';

/// Exact alarms (android_alarm_manager_plus in the app, a fake in tests).
abstract interface class AlarmBackend {
  /// [persist]: re-arm after a reboot (prayer alarms yes, the test adhan no).
  Future<void> oneShotAt(DateTime at, int id, {bool persist = true});
  Future<void> cancel(int id);
}

/// What the alarm callback needs to show and play the adhan.
class AdhanInfo {
  const AdhanInfo({required this.prayer, required this.time, required this.city, required this.hijri});
  final Prayer prayer;
  final DateTime time;
  final String city;
  final String hijri;

  Map<String, dynamic> toJson() => {'p': prayer.name, 't': time.toUtc().toIso8601String(), 'c': city, 'h': hijri};
  factory AdhanInfo.fromJson(Map<String, dynamic> j) => AdhanInfo(
        prayer: Prayer.values.byName(j['p'] as String),
        time: DateTime.parse(j['t'] as String),
        city: j['c'] as String,
        hijri: j['h'] as String,
      );
}

/// Schedules the adhan for each enabled prayer over the next [days] days.
/// Every reschedule cancels all alarms it set before, so nothing is duplicated.
class AdhanScheduler {
  AdhanScheduler(this.alarms, this.prefs, {this.window = 30});
  final AlarmBackend alarms;
  final SharedPreferences prefs;
  final int window;

  static const reminderId = 1;
  static const testId = 2;
  static const _idsKey = 'adhan.ids', _infoKey = 'adhan.info';

  /// Stable alarm id: yyyymmdd·10 + prayer index (fits a 32-bit int).
  static int idFor(DateTime date, Prayer p) => (date.year * 10000 + date.month * 100 + date.day) * 10 + p.index;

  AdhanInfo? infoFor(int id) {
    final raw = prefs.getString(_infoKey);
    if (raw == null) return null;
    final j = (jsonDecode(raw) as Map<String, dynamic>)['$id'];
    return j == null ? null : AdhanInfo.fromJson(j as Map<String, dynamic>);
  }

  Map<String, dynamic> _info() => jsonDecode(prefs.getString(_infoKey) ?? '{}') as Map<String, dynamic>;

  /// Cancels every prayer alarm this scheduler set (a pending test adhan is kept).
  Future<void> cancelAll() async {
    for (final id in prefs.getStringList(_idsKey) ?? const <String>[]) {
      await alarms.cancel(int.parse(id));
    }
    final test = _info()['$testId'];
    await prefs.remove(_idsKey);
    await prefs.setString(_infoKey, jsonEncode({'$testId': ?test}));
  }

  /// «تجربة الأذان بعد دقيقة»: one adhan a minute from now, for checking the phone's setup.
  Future<void> scheduleTest(DateTime now, PrayerSettings s) async {
    final at = now.add(const Duration(minutes: 1));
    await alarms.oneShotAt(at, testId, persist: false);
    final info = _info()..['$testId'] = AdhanInfo(prayer: Prayer.maghrib, time: at, city: s.location?.city ?? '', hijri: 'تجربة').toJson();
    await prefs.setString(_infoKey, jsonEncode(info));
  }

  /// The alarm [id] fired at [now]: returns what to play once, then forgets and cancels it so a
  /// reboot can't replay it. Alarms more than [grace] late (replayed after a reboot) are dropped.
  Future<AdhanInfo?> takeDue(int id, DateTime now, {Duration grace = const Duration(minutes: 10)}) async {
    final all = _info();
    final raw = all.remove('$id');
    await prefs.setString(_infoKey, jsonEncode(all));
    await alarms.cancel(id);
    if (raw == null) return null;
    final info = AdhanInfo.fromJson(raw as Map<String, dynamic>);
    return now.difference(info.time) > grace ? null : info;
  }

  Future<void> reschedule(List<PrayerDay> days, PrayerSettings s, DateTime now) async {
    await cancelAll();
    final local = now.toLocal();
    final end = DateTime(local.year, local.month, local.day + window);
    final ids = <int>[];
    final info = _info();
    for (final d in days) {
      if (!d.date.isBefore(end)) break;
      for (final p in adhanPrayers) {
        final t = d.times[p];
        if (t == null || !t.isAfter(now) || s.enabled[p] == false) continue;
        final id = idFor(d.date, p);
        await alarms.oneShotAt(t, id);
        ids.add(id);
        info['$id'] = AdhanInfo(prayer: p, time: t, city: s.location?.city ?? '', hijri: d.hijri).toJson();
      }
    }
    // Renew daily: a renewal killed by the system or run offline simply retries tomorrow.
    await alarms.oneShotAt(now.add(const Duration(days: 1)), reminderId);
    ids.add(reminderId);
    await prefs.setStringList(_idsKey, [for (final i in ids) '$i']);
    await prefs.setString(_infoKey, jsonEncode(info));
  }
}
